mock_provider "cloudflare" {}

mock_provider "cloudflare" {
  alias = "token_maker"
}

mock_provider "github" {}

override_resource {
  target = cloudflare_worker.component["back"]
  values = { id = "worker-back" }
}

override_resource {
  target = cloudflare_worker.component["front"]
  values = { id = "worker-front" }
}

override_resource {
  target = cloudflare_worker.component["notes"]
  values = { id = "worker-notes" }
}

override_resource {
  target = cloudflare_worker.component["till"]
  values = { id = "worker-till" }
}

override_resource {
  target = cloudflare_zero_trust_access_policy.deployment["notes"]
  values = { id = "pass-notes" }
}

override_resource {
  target = cloudflare_account_token.deployment["notes"]
  values = { value = "key-notes" }
}

override_resource {
  target = cloudflare_zero_trust_access_policy.deployment["shop"]
  values = { id = "pass-shop" }
}

override_resource {
  target = cloudflare_account_token.deployment["shop"]
  values = { value = "key-shop" }
}

override_resource {
  target = cloudflare_zero_trust_access_policy.deployment["till"]
  values = { id = "pass-till" }
}

override_resource {
  target = cloudflare_account_token.deployment["till"]
  values = { value = "key-till" }
}

variables {
  token_maker     = "example"
  is_test         = true
  account_id      = "0123456789abcdef0123456789abcdef"
  access_policies = { internet-open = "everyone", household-standard = "people", owner-sensitive = "owner" }
  folder          = "tests/repositories"
  github_owner    = "example"
}

run "it_makes_the_repositories_that_have_a_file" {
  assert {
    condition     = { for name, repository in github_repository.tenant : name => repository.visibility } == { next = "public", notes = "private", shop = "public" }
    error_message = "OpenTofu must make the repositories of repositories/, and no other."
  }

  assert {
    condition     = alltrue([for repository in github_repository.tenant : repository.archive_on_destroy])
    error_message = "A repository that loses its file must be archived, not deleted."
  }

  assert {
    condition     = keys(github_repository_ruleset.main) == ["next", "shop"] && one(github_repository_ruleset.main["shop"].rules[0].required_status_checks[0].required_check[*].context) == "test" && length(github_repository_ruleset.main["next"].rules[0].required_status_checks) == 0
    error_message = "main must be protected, with the checks that the file names."
  }
}

run "each_repository_gets_a_key_for_its_own_workers" {
  assert {
    condition     = keys(cloudflare_account_token.deployment) == ["notes", "shop", "till"]
    error_message = "A key is for the repositories of this GitHub account whose components run on Cloudflare and are not retired."
  }

  assert {
    condition = { for name, token in cloudflare_account_token.deployment : name => jsondecode(token.policies[0].resources) } == {
      for name, workers in { notes                                    = ["notes"], shop = ["back", "front"], till = ["till"] } : name => {
        "com.cloudflare.api.account.0123456789abcdef0123456789abcdef" = { for worker in workers : "com.cloudflare.edge.worker.script.worker-${worker}" => "*" }
      }
    }
    error_message = "A key must name the Workers of its repository, and nothing else."
  }

  assert {
    condition     = alltrue([for token in cloudflare_account_token.deployment : length(token.policies) == 1 && join(" ", token.policies[0].permission_groups[*].id) == "7e79ec33834341f28dd431ab73884400"])
    error_message = "A key must only edit Workers that exist."
  }
}

run "only_main_can_use_the_key" {
  assert {
    condition     = { for name, policy in github_repository_environment_deployment_policy.main : name => "${policy.repository} ${policy.environment} ${policy.branch_pattern}" } == { shop = "shop production main", till = "till production main" }
    error_message = "The environment production must let in main alone."
  }

  assert {
    condition     = keys(github_actions_environment_secret.deployment) == [for pair in setproduct(["shop", "till"], ["ACCESS_CLIENT_ID", "ACCESS_CLIENT_SECRET", "CLOUDFLARE_API_TOKEN"]) : join("/", pair)] && keys(github_actions_environment_variable.account) == ["shop", "till"]
    error_message = "The environment production must hold what a deployment needs."
  }

  assert {
    condition     = nonsensitive(github_actions_environment_secret.deployment["shop/CLOUDFLARE_API_TOKEN"].value) == "key-shop"
    error_message = "A repository must get its own key."
  }

  assert {
    condition     = keys(github_actions_secret.deployment) == ["notes/ACCESS_CLIENT_ID", "notes/ACCESS_CLIENT_SECRET", "notes/CLOUDFLARE_API_TOKEN"] && keys(github_actions_variable.account) == ["notes"]
    error_message = "Without environments, a private repository must hold the key itself."
  }
}

run "a_deployment_passes_the_sign_in_of_its_own_components" {
  assert {
    condition = {
      for name, door in cloudflare_zero_trust_access_application.worker : name => join(" ", door.policies[*].id) if !endswith(name, "-previews")
      } == {
      back  = "owner pass-shop"
      front = "owner pass-shop"
      notes = "owner pass-notes"
      old   = ""
      other = "owner"
      stock = "owner"
      till  = "owner pass-till"
    }
    error_message = "A pass must open the components of its repository, and no other."
  }

  assert {
    condition     = join(" ", cloudflare_zero_trust_access_application.address["front.example.com"].policies[*].id) == "owner pass-shop"
    error_message = "A pass must open the addresses of its components too."
  }
}

run "a_plan_with_private_rules_protects_every_repository" {
  variables {
    private_rules = true
  }

  assert {
    condition     = keys(github_repository_ruleset.main) == ["next", "notes", "shop"] && keys(github_repository_environment.production) == ["notes", "shop", "till"] && length(github_actions_secret.deployment) == 0
    error_message = "A private repository must then have the rules and the environment of a public one."
  }
}
