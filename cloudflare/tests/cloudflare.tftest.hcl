mock_provider "cloudflare" {}

override_resource {
  target = cloudflare_worker.component
}

variables {
  account_id      = "0123456789abcdef0123456789abcdef"
  access_policies = { internet-open = "everyone", household-standard = "people", owner-sensitive = "owner", deployment-admin = "check" }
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
    condition     = alltrue([for name, door in cloudflare_zero_trust_access_application.worker : [for destination in door.destinations : "${destination.type} ${destination.worker_id}"] == ["worker ${cloudflare_worker.component[name].id}"] && join(" ", door.policies[*].id) == (name == "admin" ? "owner check" : "owner")])
    error_message = "Only the owner may pass the sign-in of a Worker, and the check of its deployment if it has one."
  }

  assert {
    condition = { for address, door in cloudflare_zero_trust_access_application.address : address => "${door.destinations[0].uri} ${join(" ", door.policies[*].id)}" } == {
      "admin.example.com" = "admin.example.com owner check"
      "example.com"       = "example.com everyone"
      "team.example.com"  = "team.example.com people"
    }
    error_message = "Each open address on Cloudflare must have the policy of its audience."
  }

  assert {
    condition     = { for address, domain in cloudflare_workers_custom_domain.address : address => domain.service } == { "admin.example.com" = "admin", "example.com" = "site", "team.example.com" = "site" }
    error_message = "An address must lead to its component."
  }

  assert {
    condition     = alltrue([for worker in cloudflare_worker.component : !worker.subdomain.enabled]) && join(" ", [for name, worker in cloudflare_worker.component : name if worker.subdomain.previews_enabled]) == "admin-previews site-previews"
    error_message = "A new Worker must have no address of its own, and one for previews an address for each preview."
  }

  assert {
    condition     = keys(output.databases) == ["orders"]
    error_message = "A database on Cloudflare must be made."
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
    error_message = "A retired component must keep its Worker until its file goes."
  }

  assert {
    condition     = length(cloudflare_zero_trust_access_application.worker["admin"].policies) == 0 && length(cloudflare_zero_trust_access_application.worker["admin-previews"].policies) == 0
    error_message = "Nobody may pass the sign-in of a retired component."
  }

  assert {
    condition     = keys(cloudflare_d1_database.resource) == ["orders"]
    error_message = "A retired database must stay until its file goes."
  }
}

run "it_opens_an_address" {
  variables {
    folder = "tests/open"
  }
}

run "it_replaces_an_address_that_moves_to_another_component" {
  variables {
    folder = "tests/moved"
  }

  assert {
    condition     = cloudflare_workers_custom_domain.address["example.com"].service == "admin"
    error_message = "The address must lead to its new component."
  }

  assert {
    condition     = output.audiences["example.com"] != run.it_opens_an_address.audiences["example.com"]
    error_message = "The sign-in must be new, so that the old component closes first."
  }
}
