mock_provider "cloudflare" {}

override_resource {
  target = cloudflare_worker.component
}

variables {
  is_test         = true
  account_id      = "0123456789abcdef0123456789abcdef"
  access_policies = { internet-open = "everyone", household-standard = "people", owner-sensitive = "owner", deployment-admin = "check" }
}

run "it_reads_what_the_files_say" {
  command = plan

  variables {
    folder = "tests/good"
  }

  assert {
    condition     = length(local.mistakes) == 0
    error_message = "Files without a mistake must pass, and these have some: ${join(" ", local.mistakes)}"
  }

  assert {
    condition     = { for name, component in local.components : name => component.runs } == { album = "cloudflare", api = "cloudflare", old = "cloudflare", site = "cloudflare" }
    error_message = "Only the components on Cloudflare are made there."
  }

  assert {
    condition     = [for name, component in local.components : name if component.is_retired] == ["album", "old"]
    error_message = "A component must be retired when its own file or that of its project says so."
  }

  assert {
    condition     = { for address, endpoint in local.open : address => "${endpoint.to} ${endpoint.open_to}" } == { "api.example.com" = "api platform", "example.com" = "site internet" }
    error_message = "An address must say where it leads and who can open it, unless nobody can."
  }
}

run "it_names_each_mistake" {
  command = plan

  variables {
    folder = "tests/mistakes"
  }

  assert {
    condition     = jsonencode(local.mistakes) == jsonencode(yamldecode(file("tests/mistakes.yaml")))
    error_message = "The mistakes must be those of tests/mistakes.yaml, and they are:\n${yamlencode(local.mistakes)}"
  }

  expect_failures = [terraform_data.files]
}

run "a_reserved_domain_does_not_reserve_what_is_under_it" {
  command = plan

  variables {
    folder = "tests/reserved-domain"
  }

  assert {
    condition     = local.mistakes == ["projects/shop/endpoints/example.com.yaml: the platform keeps this address for itself."]
    error_message = "Only the domain itself is reserved, and the mistakes are: ${join(" ", local.mistakes)}"
  }

  expect_failures = [terraform_data.files]
}

run "an_address_belongs_to_the_closest_domain" {
  command = plan

  variables {
    folder = "tests/nested-domains"
  }

  assert {
    condition     = length(local.mistakes) == 0
    error_message = "A domain is free although the one above it is reserved: ${join(" ", local.mistakes)}"
  }

  assert {
    condition = { for endpoint in local.endpoints : endpoint.name => endpoint.domain } == {
      "a.team.example.com" = "team.example.com"
      "www.example.com"    = "example.com"
      "x.apps.example.org" = "apps.example.org"
    }
    error_message = "The longest domain must win."
  }
}

run "it_refuses_what_it_does_not_make" {
  command = plan

  variables {
    folder = "tests/not-made"
  }

  expect_failures = [terraform_data.files]

  assert {
    condition     = local.mistakes == ["projects/shop/resources/news.yaml: OpenTofu makes no event-stream on cloudflare yet."]
    error_message = "Only the event stream is a mistake, and the mistakes are: ${join(" ", local.mistakes)}"
  }
}

run "it_names_each_mistake_of_the_storage" {
  command = plan

  variables {
    folder = "tests/storage-mistakes"
  }

  expect_failures = [terraform_data.files]

  assert {
    condition = local.mistakes == [
      "projects/shop/resources/ab.yaml: its name needs 3 characters at least.",
      "projects/shop/resources/mail.yaml: only a database that runs elsewhere can have hyperdrive.",
      "projects/shop/resources/near.yaml: only a database that runs elsewhere can have hyperdrive.",
      "projects/house/resources/diary.yaml: house stays at home, so Cloudflare cannot reach it.",
    ]
    error_message = "The mistakes are:\n${join("\n", local.mistakes)}"
  }
}
