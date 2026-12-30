mock_provider "cloudflare" {}

override_module {
  target = module.found
  outputs = {
    workers  = ["admin", "admin-previews", "site", "site-previews"]
    deployed = ["site"]
    zones    = { "example.com" = "zone" }
    policies = { internet-open = "everyone", household-standard = "people", owner-sensitive = "owner" }
  }
}

variables {
  account_id = "0123456789abcdef0123456789abcdef"
}

run "it_opens_what_the_files_open" {
  variables {
    folder = "tests/open"
  }

  assert {
    condition     = keys(cloudflare_worker.component) == ["admin", "admin-previews", "site", "site-previews"]
    error_message = "Each component on Cloudflare must have a Worker, and one for its previews."
  }

  assert {
    condition     = alltrue([for name, door in cloudflare_zero_trust_access_application.worker : [for destination in door.destinations : "${destination.type} ${destination.worker_id}"] == ["worker ${cloudflare_worker.component[name].id}"] && [for policy in door.policies : policy.id] == ["owner"]])
    error_message = "Only the owner may pass the sign-in of a Worker."
  }

  assert {
    condition = { for address, door in cloudflare_zero_trust_access_application.address : address => "${door.destinations[0].uri} ${door.policies[0].id}" } == {
      "admin.example.com" = "admin.example.com owner"
      "example.com"       = "example.com everyone"
      "team.example.com"  = "team.example.com people"
    }
    error_message = "Each open address on Cloudflare must have the policy of its audience."
  }

  assert {
    condition     = { for address, domain in cloudflare_workers_custom_domain.address : address => "${domain.service} ${domain.zone_id}" } == { "example.com" = "site zone", "team.example.com" = "site zone" }
    error_message = "An address must lead to its component, once that has code."
  }

  assert {
    condition     = alltrue([for worker in cloudflare_worker.component : !worker.subdomain.enabled && !worker.subdomain.previews_enabled])
    error_message = "A new Worker must have no address of its own."
  }

  assert {
    condition     = output.waits == tolist(["admin.example.com"])
    error_message = "An address must wait while its component has no code."
  }
}

run "it_closes_what_the_files_close" {
  variables {
    folder = "tests/closed"
  }

  assert {
    condition     = keys(cloudflare_workers_custom_domain.address) == ["team.example.com"] && keys(cloudflare_zero_trust_access_application.address) == ["team.example.com"]
    error_message = "An address must go when it is open to nobody or its component is retired."
  }

  assert {
    condition     = cloudflare_zero_trust_access_application.address["team.example.com"].policies[0].id == "owner"
    error_message = "An address must follow a change of its audience."
  }

  assert {
    condition     = keys(cloudflare_worker.component) == ["admin", "admin-previews", "site", "site-previews"]
    error_message = "A retired component must keep its Worker, unless its last day is over and the Worker is gone."
  }

  assert {
    condition     = length(cloudflare_zero_trust_access_application.worker["admin"].policies) == 0 && length(cloudflare_zero_trust_access_application.worker["admin-previews"].policies) == 0
    error_message = "Nobody may pass the sign-in of a retired component."
  }
}

run "it_changes_nothing_when_a_file_has_a_mistake" {
  command = plan

  variables {
    folder = "tests/mistaken"
  }

  expect_failures = [terraform_data.files]
}

run "it_opens_an_address" {
  variables {
    folder = "tests/open"
  }
}

run "it_replaces_an_address_that_moves_to_another_component" {
  override_module {
    target = module.found
    outputs = {
      workers  = ["admin", "admin-previews", "site", "site-previews"]
      deployed = ["admin", "site"]
      zones    = { "example.com" = "zone" }
      policies = { internet-open = "everyone", household-standard = "people", owner-sensitive = "owner" }
    }
  }

  variables {
    folder = "tests/moved"
  }

  assert {
    condition     = cloudflare_workers_custom_domain.address["example.com"].service == "admin"
    error_message = "The address must lead to its new component."
  }

  assert {
    condition     = output.doors["example.com"].domain != run.it_opens_an_address.doors["example.com"].domain && output.doors["example.com"].sign_in != run.it_opens_an_address.doors["example.com"].sign_in
    error_message = "The address and its sign-in must both be new, so that the old component closes first."
  }
}

run "an_address_waits_for_the_zone_of_its_domain" {
  command = plan

  override_module {
    target = module.found
    outputs = {
      workers  = ["admin", "admin-previews", "site", "site-previews"]
      deployed = ["admin", "site"]
      zones    = {}
      policies = { internet-open = "everyone", household-standard = "people", owner-sensitive = "owner" }
    }
  }

  variables {
    folder = "tests/moved"
  }

  assert {
    condition     = output.waits == tolist(["example.com"])
    error_message = "One domain without a zone must not stop the others."
  }
}
