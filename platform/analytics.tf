locals {
  table_names = { for name in keys(local.analytics) : name => replace(name, "-", "_") }
}

resource "cloudflare_r2_data_catalog" "resource" {
  for_each = local.analytics

  account_id  = var.account_id
  bucket_name = cloudflare_r2_bucket.resource[each.key].name

  lifecycle {
    prevent_destroy = !var.is_test
  }
}

resource "cloudflare_pipeline_stream" "resource" {
  for_each = local.with_token

  account_id     = var.account_id
  name           = "stream_${local.table_names[each.key]}"
  format         = { type = "json", unstructured = true }
  http           = { enabled = false, authentication = true }
  worker_binding = { enabled = true }

  lifecycle {
    prevent_destroy = !var.is_test
    ignore_changes  = [format, schema]
  }

  depends_on = [terraform_data.files]
}

resource "cloudflare_pipeline_sink" "resource" {
  for_each = local.with_token

  account_id = var.account_id
  name       = "sink_${local.table_names[each.key]}"
  type       = "basin_catalog"
  format     = { type = "parquet" }
  config = {
    account_id = var.account_id
    bucket     = cloudflare_r2_data_catalog.resource[each.key].bucket_name
    namespace  = "default"
    table_name = "events"
    token      = var.catalog_token
  }

  lifecycle {
    prevent_destroy = !var.is_test
    ignore_changes  = [config, format, schema]
  }
}

resource "cloudflare_pipeline" "resource" {
  for_each = local.with_token

  account_id = var.account_id
  name       = "pipeline_${local.table_names[each.key]}"
  sql        = "INSERT INTO ${cloudflare_pipeline_sink.resource[each.key].name} SELECT * FROM ${cloudflare_pipeline_stream.resource[each.key].name}"

  lifecycle {
    prevent_destroy = !var.is_test
  }
}
