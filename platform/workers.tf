locals {
  previews = { for name, component in local.components : "${name}${local.previews_suffix}" => component }
  workers  = merge(local.previews, local.components)
  checks   = { for name, component in local.components : name => contains(keys(local.deployed), name) ? [cloudflare_zero_trust_access_policy.deployment[component.repository].id] : [] }
}

resource "cloudflare_worker" "component" {
  for_each = local.workers

  account_id = var.account_id
  name       = each.key
  subdomain  = { enabled = false, previews_enabled = contains(keys(local.previews), each.key) }

  lifecycle {
    prevent_destroy = !var.is_test
    ignore_changes  = [logpush, observability, previews_base_config, subdomain, tags, tail_consumers]
  }

  depends_on = [terraform_data.files]
}

resource "cloudflare_zero_trust_access_application" "worker" {
  for_each = local.workers

  account_id           = var.account_id
  type                 = "self_hosted"
  name                 = "worker ${each.key}"
  app_launcher_visible = false
  destinations         = [{ type = "worker", worker_id = cloudflare_worker.component[each.key].id }]
  policies = [
    for index, id in each.value.is_retired ? [] : concat([var.access_policies["owner-sensitive"]], lookup(local.checks, each.key, [])) :
    { id = id, precedence = index + 1 }
  ]

  lifecycle {
    ignore_changes = [oauth_configuration, session_duration]
  }

  depends_on = [cloudflare_zero_trust_access_application.address]
}
