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
    condition     = local.mistakes == ["types/resources/event-stream.yaml: cloudflare makes artifacts, basin, d1, kv, queues, r2, and no k2."]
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
      "projects/shop/resources/ev.yaml: its name needs 3 characters at least.",
      "projects/shop/resources/mail.yaml: only the type database can have hyperdrive, and only elsewhere.",
      "projects/shop/resources/near.yaml: only the type database can have hyperdrive, and only elsewhere.",
      "projects/house/resources/diary.yaml: house stays at home, so Cloudflare cannot reach it.",
    ]
    error_message = "The mistakes are:\n${join("\n", local.mistakes)}"
  }
}

run "it_names_each_mistake_of_the_types" {
  command = plan

  variables {
    folder = "tests/type-mistakes"
  }

  expect_failures = [terraform_data.files]

  assert {
    condition = local.mistakes == [
      "types/notes.yaml: no file belongs here.",
      "projects/shop/components/robot.yaml: types/components/robot.yaml is missing.",
      "projects/shop/resources/photos.yaml: cloudflare offers no file-storage.",
      "projects/shop/resources/mail.yaml: queue has no size to choose.",
      "site: two types have this name.",
      "types/resources/database.yaml: platform.yaml has no place moon.",
      "types/components/robot-arm.yaml: cloudflare makes worker, and no other thing.",
      "types/components/site.yaml: cloudflare makes worker, and no pages.",
      "types/resources/cache.yaml: cloudflare makes artifacts, basin, d1, kv, queues, r2, and no other thing.",
      "types/resources/vault.yaml: it is not offered at its keeper, home.",
      "types/resources/vault.yaml: every place has to say what it speaks, or none.",
      "types/resources/ledger.yaml: it writes what it speaks in two ways.",
    ]
    error_message = "The mistakes are:\n${join("\n", local.mistakes)}"
  }
}

run "it_names_each_mistake_of_the_releases" {
  command = plan

  variables {
    folder = "tests/releases"
  }

  expect_failures = [terraform_data.files]

  assert {
    condition = local.mistakes == [
      "projects/shop/components/far.yaml: elsewhere offers no web-app.",
      "projects/shop/releases/loose.yaml: its image needs a version and a digest.",
      "projects/shop/releases/gone.yaml: shop has no component gone.",
      "projects/shop/releases/far.yaml: far runs on elsewhere, which runs no image, so its version comes from its deployment.",
      "projects/shop/releases/site.yaml: site runs on cloudflare, which runs no image, so its version comes from its deployment.",
      "projects/shop/releases/other.yaml: it runs images.example.com/mia/other, but projects/shop/components/other.yaml says images.example.com/lea/other.",
    ]
    error_message = "The mistakes are:\n${join("\n", local.mistakes)}"
  }
}

run "it_names_each_mistake_on_a_cluster" {
  command = plan

  variables {
    folder = "tests/clusters"
  }

  expect_failures = [terraform_data.files]

  assert {
    condition = local.mistakes == [
      "projects/shop/components/site.yaml: home makes no storage yet, so it cannot use orders.",
      "projects/shop/components/123.yaml: YAML does not read this name as text, so a cluster refuses it.",
      "types/components/scheduled-task.yaml: home makes workload, and no timer.",
      "types/components/web-app.yaml: office makes workload, and no other thing.",
      "types/resources/database.yaml: home makes nothing of this kind, and no postgres.",
      "projects/shop/endpoints/a.b.example.com.yaml: on a cluster, Cloudflare has a certificate for one name before example.com at most.",
    ]
    error_message = "The mistakes are:\n${join("\n", local.mistakes)}"
  }
}

run "the_example_of_the_clusters_has_no_mistake" {
  command = plan

  variables {
    folder = "../kubernetes/tests/files"
  }

  assert {
    condition     = length(local.mistakes) == 0
    error_message = "The mistakes are:\n${join("\n", local.mistakes)}"
  }
}
