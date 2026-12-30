run "it_reads_what_the_files_say" {
  command = plan

  variables {
    folder = "tests/good"
  }

  assert {
    condition     = length(output.mistakes) == 0
    error_message = "Files without a mistake must pass, and these have some: ${join(" ", output.mistakes)}"
  }

  assert {
    condition     = { for name, component in output.components : name => component.runs } == { album = "cloudflare", api = "cloudflare", kiosk = "home", old = "cloudflare", site = "cloudflare" }
    error_message = "Each component must say where it runs."
  }

  assert {
    condition     = [for name, component in output.components : name if component.retired] == ["album", "old"]
    error_message = "A component must be retired when its own file or that of its project says so."
  }

  assert {
    condition     = output.endpoints["api.example.com"] == { to = "api", open_to = "platform", domain = "example.com" }
    error_message = "An endpoint must say where it leads, who can open it, and its domain."
  }
}

run "it_names_each_mistake" {
  command = plan

  variables {
    folder = "tests/mistakes"
  }

  assert {
    condition     = jsonencode(output.mistakes) == jsonencode(yamldecode(file("tests/mistakes.yaml")))
    error_message = "The mistakes must be those of tests/mistakes.yaml, and they are:\n${yamlencode(output.mistakes)}"
  }
}

run "a_reserved_domain_does_not_reserve_what_is_under_it" {
  command = plan

  variables {
    folder = "tests/reserved-domain"
  }

  assert {
    condition     = output.mistakes == ["projects/shop/endpoints/example.com.yaml: the platform keeps this address for itself."]
    error_message = "Only the domain itself is reserved, and the mistakes are: ${join(" ", output.mistakes)}"
  }
}
