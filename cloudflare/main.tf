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
    if contains(keys(module.found.workers), name) || try(tonumber(replace(component.until, "-", "")) >= local.today, true)
  }

  resources = { for name, resource in module.files.resources : name => resource if resource.runs == local.place }
  databases = {
    for name, resource in local.resources : name => resource
    if resource.type == "database" && (contains(keys(module.found.databases), name) || try(tonumber(replace(resource.until, "-", "")) >= local.today, true))
  }
  not_made = [for name, resource in local.resources : name if resource.type != "database"]

  deployment_policy = { for name in keys(local.components) : name => try([module.found.policies["deployment-${name}"]], []) }

  open = {
    for address, endpoint in module.files.endpoints : address => endpoint
    if contains(keys(local.policies), endpoint.open_to) && try(!local.components[endpoint.to].retired, false)
  }
  live = { for address, endpoint in local.open : address => endpoint if try(module.found.addresses[address].to, null) == endpoint.to }
  ready = {
    for address, endpoint in local.open : address => endpoint
    if contains(module.found.deployed, endpoint.to) && contains(keys(module.found.zones), endpoint.domain)
  }
  attached = merge(local.live, local.ready)
}

resource "terraform_data" "files" {
  lifecycle {
    precondition {
      condition     = length(module.files.mistakes) == 0
      error_message = join("\n", module.files.mistakes)
    }
    precondition {
      condition     = length(local.not_made) == 0
      error_message = "On Cloudflare, this makes databases only, and not ${join(", ", local.not_made)}."
    }
    precondition {
      condition     = length(module.found.zones) > 0 && length(module.found.workers) > 0
      error_message = "Cloudflare names no domain or no Worker, and this account has both. Check the rights of the token."
    }
  }
}

resource "cloudflare_worker" "component" {
  for_each = local.workers

  account_id = var.account_id
  name       = each.key
  subdomain  = { enabled = false, previews_enabled = contains(keys(local.previews), each.key) }

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [logpush, observability, previews_base_config, subdomain, tags, tail_consumers]
  }

  depends_on = [terraform_data.files]
}

resource "cloudflare_d1_database" "resource" {
  for_each = local.databases

  account_id            = var.account_id
  name                  = each.key
  primary_location_hint = "weur"

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [primary_location_hint, read_replication]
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
  policies = [
    for index, id in each.value.retired ? [] : concat([module.found.policies[local.policies.platform]], try(local.deployment_policy[each.key], [])) :
    { id = id, precedence = index + 1 }
  ]

  lifecycle {
    ignore_changes = [oauth_configuration, session_duration]
  }

  depends_on = [cloudflare_zero_trust_access_application.address]
}

resource "cloudflare_zero_trust_access_application" "address" {
  for_each = local.open

  account_id           = var.account_id
  type                 = "self_hosted"
  name                 = each.key
  app_launcher_visible = false
  destinations         = [{ type = "public", uri = each.key }]
  policies = [
    for index, id in concat([module.found.policies[local.policies[each.value.open_to]]], each.value.open_to == "internet" ? [] : local.deployment_policy[each.value.to]) :
    { id = id, precedence = index + 1 } if contains(keys(local.attached), each.key)
  ]

  lifecycle {
    ignore_changes       = [oauth_configuration, session_duration]
    replace_triggered_by = [terraform_data.leads_to[each.key]]
  }

  depends_on = [terraform_data.files]
}

resource "cloudflare_workers_custom_domain" "address" {
  for_each = local.attached

  account_id = var.account_id
  hostname   = each.key
  service    = each.value.to
  zone_id    = try(module.found.zones[each.value.domain], module.found.addresses[each.key].zone)

  lifecycle {
    replace_triggered_by = [terraform_data.leads_to[each.key]]
  }

  depends_on = [cloudflare_zero_trust_access_application.worker]
}
