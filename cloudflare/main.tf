module "files" {
  source = "./files"

  folder = var.folder
}

module "found" {
  source = "./found"

  account_id = var.account_id
}

locals {
  place = "cloudflare"

  policies = {
    internet = "internet-open"
    sign-in  = "household-standard"
    platform = "owner-sensitive"
  }

  components = { for name, component in module.files.components : name => component if component.runs == local.place }
  previews   = { for name, component in local.components : "${name}${module.files.previews_suffix}" => component }

  today = tonumber(formatdate("YYYYMMDD", plantimestamp()))
  workers = {
    for name, component in merge(local.previews, local.components) : name => component
    if contains(module.found.workers, name) || try(tonumber(replace(component.until, "-", "")) >= local.today, true)
  }

  open = {
    for address, endpoint in module.files.endpoints : address => endpoint
    if contains(keys(local.policies), endpoint.open_to) && try(!local.components[endpoint.to].retired, false)
  }
  attached = { for address, endpoint in local.open : address => endpoint if contains(module.found.deployed, endpoint.to) && contains(keys(module.found.zones), endpoint.domain) }
}

resource "terraform_data" "files" {
  lifecycle {
    precondition {
      condition     = length(module.files.mistakes) == 0
      error_message = join("\n", module.files.mistakes)
    }
  }
}

resource "cloudflare_worker" "component" {
  for_each = local.workers

  account_id = var.account_id
  name       = each.key
  subdomain  = { enabled = false, previews_enabled = false }

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [logpush, observability, previews_base_config, subdomain, tags, tail_consumers]
  }

  depends_on = [terraform_data.files]
}

resource "terraform_data" "leads_to" {
  for_each = local.open

  input = each.value.to
}

resource "cloudflare_zero_trust_access_application" "worker" {
  for_each = local.workers

  account_id           = var.account_id
  type                 = "self_hosted"
  name                 = "worker ${each.key}"
  app_launcher_visible = false
  destinations         = [{ type = "worker", worker_id = cloudflare_worker.component[each.key].id }]
  policies             = each.value.retired ? [] : [{ id = module.found.policies[local.policies.platform], precedence = 1 }]

  depends_on = [cloudflare_zero_trust_access_application.address]
}

resource "cloudflare_zero_trust_access_application" "address" {
  for_each = local.open

  account_id           = var.account_id
  type                 = "self_hosted"
  name                 = each.key
  app_launcher_visible = false
  destinations         = [{ type = "public", uri = each.key }]
  policies             = [{ id = module.found.policies[local.policies[each.value.open_to]], precedence = 1 }]

  lifecycle {
    replace_triggered_by = [terraform_data.leads_to[each.key]]
  }

  depends_on = [terraform_data.files]
}

resource "cloudflare_workers_custom_domain" "address" {
  for_each = local.attached

  account_id = var.account_id
  hostname   = each.key
  service    = each.value.to
  zone_id    = module.found.zones[each.value.domain]

  lifecycle {
    replace_triggered_by = [terraform_data.leads_to[each.key]]
  }

  depends_on = [cloudflare_zero_trust_access_application.worker]
}
