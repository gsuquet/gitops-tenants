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
