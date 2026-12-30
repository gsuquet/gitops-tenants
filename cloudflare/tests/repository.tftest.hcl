mock_provider "cloudflare" {}

override_resource {
  target = cloudflare_worker.component
}

override_resource {
  target = cloudflare_d1_database.resource
}

override_resource {
  target = cloudflare_workers_custom_domain.address
}

override_module {
  target = module.found
  outputs = {
    databases = {}
    workers   = { other = "9" }
    addresses = {}
    deployed  = []
    zones     = { "example.org" = "other" }
    policies  = { internet-open = "everyone", household-standard = "people", owner-sensitive = "owner" }
  }
}

variables {
  account_id = "0123456789abcdef0123456789abcdef"
}

run "the_files_of_this_repository_have_no_mistake" {
  command = plan

  assert {
    condition     = length(module.files.mistakes) == 0
    error_message = join("\n", module.files.mistakes)
  }
}

run "it_takes_over_what_was_made_before_it" {
  command = plan

  override_module {
    target = module.found
    outputs = {
      databases = { atrium-index = "6" }
      workers   = { portfolio = "9" }
      addresses = { "gsuquet.com" = { id = "8", to = "portfolio", zone = "7" } }
      deployed  = ["portfolio"]
      zones     = { "gsuquet.com" = "7" }
      policies  = { internet-open = "everyone", household-standard = "people", owner-sensitive = "owner" }
    }
  }

  assert {
    condition     = keys(cloudflare_workers_custom_domain.address) == ["gsuquet.com"] && output.waits == tolist(["atrium.gsuquet.com"])
    error_message = "The address of the portfolio must stay open, and that of Atrium must wait for its code."
  }
}
