resource "cloudflare_r2_bucket" "resource" {
  for_each = local.buckets

  account_id = var.account_id
  name       = each.key
  location   = "weur"

  lifecycle {
    prevent_destroy = !var.is_test
    ignore_changes  = [location, storage_class]
  }

  depends_on = [terraform_data.files]
}

resource "cloudflare_queue" "resource" {
  for_each = local.queues

  account_id = var.account_id
  queue_name = each.key

  lifecycle {
    prevent_destroy = !var.is_test
    ignore_changes  = [settings]
  }

  depends_on = [terraform_data.files]
}

resource "cloudflare_workers_kv_namespace" "resource" {
  for_each = local.caches

  account_id = var.account_id
  title      = each.key

  lifecycle {
    prevent_destroy = !var.is_test
  }

  depends_on = [terraform_data.files]
}
