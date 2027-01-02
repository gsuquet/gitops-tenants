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
  folder          = "tests/storage"

  database_passwords = "{\"stock\": \"two\", \"ledger\": null}"
  catalog_token      = ""
}

run "it_leaves_out_only_what_has_no_secret" {
  command = plan

  assert {
    condition     = join(" ", output.without_secret) == "ledger page-visits"
    error_message = "What has no secret must be named: ${join(" ", output.without_secret)}"
  }

  assert {
    condition     = keys(cloudflare_hyperdrive_config.resource) == ["stock"] && length(cloudflare_pipeline.resource) == 0 && length(cloudflare_r2_bucket.resource) == 3
    error_message = "Everything else must still be made."
  }
}
