data "cloudflare_workers" "all" {
  account_id = var.account_id
}

data "cloudflare_zones" "all" {
  account = { id = var.account_id }
}

data "cloudflare_zero_trust_access_policies" "all" {
  account_id = var.account_id
}
