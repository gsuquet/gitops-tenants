mock_provider "cloudflare" {}
mock_provider "github" {}

variables {
  account_id      = "0123456789abcdef0123456789abcdef"
  access_policies = { internet-open = "everyone", household-standard = "people", owner-sensitive = "owner" }
  folder          = "tests/storage"

  database_passwords = "{\"ledger\": \"$${a}%%{b}\", \"stock\": 123456}"
  catalog_token      = "three"
}

run "it_makes_each_type_of_storage" {
  assert {
    condition     = keys(cloudflare_d1_database.resource) == ["orders"]
    error_message = "Only a database that runs on Cloudflare is made there."
  }

  assert {
    condition     = keys(cloudflare_r2_bucket.resource) == ["old-photos", "page-visits", "photos"]
    error_message = "File storage and analytics must have a bucket, also when they are retired."
  }

  assert {
    condition     = keys(cloudflare_queue.resource) == ["mail"] && keys(cloudflare_workers_kv_namespace.resource) == ["prices"]
    error_message = "A queue and a cache must be made."
  }

  assert {
    condition     = keys(output.caches) == ["prices"] && keys(output.connections) == ["ledger", "stock"] && keys(output.streams) == ["page-visits"]
    error_message = "The outputs must show each identifier that a component needs."
  }
}

run "it_brings_events_to_a_table" {
  assert {
    condition     = keys(cloudflare_r2_data_catalog.resource) == ["page-visits"] && cloudflare_r2_data_catalog.resource["page-visits"].bucket_name == "page-visits"
    error_message = "Analytics must have a catalog on its own bucket."
  }

  assert {
    condition     = !cloudflare_pipeline_stream.resource["page-visits"].http.enabled && cloudflare_pipeline_stream.resource["page-visits"].worker_binding.enabled
    error_message = "Only a component may send events, and nobody from the internet."
  }

  assert {
    condition     = cloudflare_pipeline_sink.resource["page-visits"].config.bucket == "page-visits" && nonsensitive(cloudflare_pipeline_sink.resource["page-visits"].config.token) == "three"
    error_message = "Events must go to the bucket, with the token of the resource."
  }

  assert {
    condition     = cloudflare_pipeline.resource["page-visits"].sql == "INSERT INTO sink_page_visits SELECT * FROM stream_page_visits"
    error_message = "The pipeline must bring each event from the stream to the table."
  }
}

run "it_reaches_a_database_elsewhere" {
  assert {
    condition = { for name, connection in cloudflare_hyperdrive_config.resource : name => "${connection.origin.scheme}://${connection.origin.user}@${connection.origin.host}:${connection.origin.port}/${connection.origin.database}" } == {
      ledger = "postgres://shop@db.example.com:5432/db"
      stock  = "mysql://shop@db.example.com:3307/db"
    }
    error_message = "Hyperdrive must lead to the database that the file names."
  }

  assert {
    condition     = nonsensitive(cloudflare_hyperdrive_config.resource["ledger"].origin.password) == "$${a}%%{b}"
    error_message = "A password must arrive as it is."
  }

  assert {
    condition     = cloudflare_hyperdrive_config.resource["ledger"].caching.disabled
    error_message = "A component must read what it has just written."
  }
}

run "it_leaves_out_only_what_has_no_secret" {
  command = plan

  variables {
    database_passwords = "{\"stock\": \"two\", \"ledger\": null}"
    catalog_token      = ""
  }

  state_key = "without_secret"

  assert {
    condition     = join(" ", output.without_secret) == "ledger page-visits"
    error_message = "What has no secret must be named: ${join(" ", output.without_secret)}"
  }

  assert {
    condition     = keys(cloudflare_hyperdrive_config.resource) == ["stock"] && length(cloudflare_pipeline.resource) == 0 && length(cloudflare_r2_bucket.resource) == 3
    error_message = "Everything else must still be made."
  }
}
