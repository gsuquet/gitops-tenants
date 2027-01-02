mock_provider "cloudflare" {}

mock_provider "cloudflare" {
  alias = "token_maker"
}

mock_provider "github" {}

variables {
  token_maker     = "example"
  is_test         = true
  account_id      = "0123456789abcdef0123456789abcdef"
  access_policies = { internet-open = "everyone", household-standard = "people", owner-sensitive = "owner" }
  folder          = "tests/given"

  database_passwords = "{\"ledger\": \"one\"}"
  catalog_token      = "two"
}

override_resource {
  target = cloudflare_d1_database.resource["orders"]
  values = { uuid = "id-of-orders" }
}

override_resource {
  target = cloudflare_d1_database.resource["stock"]
  values = { uuid = "id-of-stock" }
}

override_resource {
  target = cloudflare_d1_database.resource["pages"]
  values = { uuid = "id-of-pages" }
}

override_resource {
  target = cloudflare_workers_kv_namespace.resource["prices"]
  values = { id = "id-of-prices" }
}

override_resource {
  target = cloudflare_hyperdrive_config.resource["ledger"]
  values = { id = "id-of-ledger" }
}

override_resource {
  target = cloudflare_pipeline_stream.resource["visits"]
  values = { id = "id-of-visits" }
}

run "it_gives_a_component_what_it_uses" {
  assert {
    condition = { for kind, given in output.given.workers.front : kind => given if !contains(["durable_object_namespace", "service", "workflow"], kind) } == {
      artifacts    = ["drafts"]
      d1           = ["id-of-orders"]
      hyperdrive   = ["id-of-ledger"]
      kv_namespace = ["id-of-prices"]
      pipelines    = ["id-of-visits"]
      queue        = ["mail"]
      r2_bucket    = ["photos", "visits"]
    }
    error_message = "A component must get the storage in its uses, and no other."
  }

  assert {
    condition     = output.given.workers.diary.d1 == ["id-of-pages"] && output.given.workers.back.d1 == []
    error_message = "A component must not get the storage of another one."
  }
}

run "it_gives_calls_to_what_is_open" {
  assert {
    condition     = output.given.workers.diary.service == ["back", "diary", "front"] && output.given.workers.front.service == ["back", "front", "office", "old"]
    error_message = "A component may call its own project, and what is open to projects or to the internet."
  }

  assert {
    condition     = output.given.workers.diary.durable_object_namespace == ["diary"] && output.given.workers.front.workflow == ["back", "front", "office", "old"]
    error_message = "A component may reach the Durable Objects and the workflows of its own project alone."
  }
}

run "it_gives_nothing_to_the_previews" {
  assert {
    condition     = keys(output.given.workers) == ["back", "diary", "front", "office", "old"]
    error_message = "The files name no storage for the previews."
  }
}

run "it_names_what_has_an_identifier" {
  assert {
    condition = output.given.ids == {
      d1           = { orders = "id-of-orders", pages = "id-of-pages", stock = "id-of-stock" }
      hyperdrive   = { ledger = "id-of-ledger" }
      kv_namespace = { prices = "id-of-prices" }
      pipelines    = { visits = "id-of-visits" }
    }
    error_message = "The name in the files must lead to each identifier."
  }
}

run "it_gives_nothing_that_is_not_made" {
  variables {
    database_passwords = "{}"
    catalog_token      = ""
  }

  assert {
    condition     = output.given.workers.front.hyperdrive == [] && output.given.workers.front.pipelines == [] && output.given.workers.front.d1 == ["id-of-orders"]
    error_message = "What waits for its secret has no identifier to give."
  }
}

run "it_leaves_its_storage_to_what_is_retired" {
  assert {
    condition     = output.given.workers.old.d1 == ["id-of-stock"]
    error_message = "A retired component keeps its storage until its Worker is deleted."
  }
}
