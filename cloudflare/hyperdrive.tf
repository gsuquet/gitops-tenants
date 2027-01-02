resource "cloudflare_hyperdrive_config" "resource" {
  for_each = local.with_password

  account_id = var.account_id
  name       = each.key
  caching    = { disabled = true }
  origin = {
    scheme   = try(each.value.scheme, "postgres")
    host     = each.value.host
    port     = try(each.value.port, try(each.value.scheme, "postgres") == "mysql" ? 3306 : 5432)
    database = each.value.database
    user     = each.value.user
    password = local.passwords[each.key]
  }

  lifecycle {
    prevent_destroy = !var.is_test
    ignore_changes  = [mtls, origin_connection_limit]
  }

  depends_on = [terraform_data.files]
}
