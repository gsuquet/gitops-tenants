locals {
  audiences = {
    internet = "internet-open"
    sign-in  = "household-standard"
    platform = "owner-sensitive"
  }
}

resource "terraform_data" "leads_to" {
  for_each = local.open

  input = each.value.to
}

resource "cloudflare_zero_trust_access_application" "address" {
  for_each = local.open

  account_id           = var.account_id
  type                 = "self_hosted"
  name                 = each.key
  app_launcher_visible = false
  destinations         = [{ type = "public", uri = each.key }]
  policies = [
    for index, id in concat([var.access_policies[local.audiences[each.value.open_to]]], each.value.open_to == "internet" ? [] : local.checks[each.value.to]) :
    { id = id, precedence = index + 1 }
  ]

  lifecycle {
    ignore_changes       = [oauth_configuration, session_duration]
    replace_triggered_by = [terraform_data.leads_to[each.key]]
  }

  depends_on = [terraform_data.files]
}

resource "cloudflare_workers_custom_domain" "address" {
  for_each = local.open

  account_id = var.account_id
  hostname   = each.key
  service    = each.value.to

  lifecycle {
    replace_triggered_by = [terraform_data.leads_to[each.key]]
  }

  depends_on = [cloudflare_zero_trust_access_application.worker]
}
