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
    for index, id in concat([var.access_policies[local.audiences[each.value.open_to]]], each.value.open_to == "internet" ? [] : lookup(local.checks, each.value.to, [])) :
    { id = id, precedence = index + 1 }
  ]

  lifecycle {
    ignore_changes       = [oauth_configuration, session_duration]
    replace_triggered_by = [terraform_data.leads_to[each.key]]
  }

  depends_on = [terraform_data.files]
}

resource "cloudflare_workers_custom_domain" "address" {
  for_each = { for address, endpoint in local.open : address => endpoint if endpoint.cluster == null }

  account_id = var.account_id
  hostname   = each.key
  service    = each.value.to

  lifecycle {
    replace_triggered_by = [terraform_data.leads_to[each.key]]
  }

  depends_on = [cloudflare_zero_trust_access_application.worker]
}

locals {
  on_tunnels = { for address, endpoint in local.open : address => endpoint if endpoint.cluster != null }
}

data "cloudflare_zero_trust_tunnel_cloudflared" "cluster" {
  for_each = toset([for endpoint in local.on_tunnels : endpoint.cluster])

  account_id = var.account_id
  filter     = { name = each.key, is_deleted = false }
}

data "cloudflare_zone" "address" {
  for_each = toset([for endpoint in local.on_tunnels : endpoint.zone if endpoint.zone != null])

  filter = { account = { id = var.account_id }, name = each.key }
}

resource "cloudflare_dns_record" "address" {
  for_each = local.on_tunnels

  zone_id = data.cloudflare_zone.address[each.value.zone].id
  name    = each.key
  type    = "CNAME"
  content = "${data.cloudflare_zero_trust_tunnel_cloudflared.cluster[each.value.cluster].id}.cfargotunnel.com"
  proxied = true
  ttl     = 1

  lifecycle {
    replace_triggered_by = [terraform_data.leads_to[each.key]]
  }

  depends_on = [cloudflare_zero_trust_access_application.address]
}
