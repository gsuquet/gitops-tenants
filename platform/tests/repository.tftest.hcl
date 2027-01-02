mock_provider "cloudflare" {}

mock_provider "cloudflare" {
  alias = "token_maker"
}

mock_provider "github" {}

override_resource {
  target = cloudflare_worker.component
}

variables {
  token_maker = "example"
  is_test     = true
  account_id  = "0123456789abcdef0123456789abcdef"
}

run "the_files_of_this_repository_have_no_mistake" {
  command = plan

  assert {
    condition     = length(local.mistakes) == 0
    error_message = join("\n", local.mistakes)
  }
}

run "nobody_is_asked_to_sign_in_at_the_portfolio" {
  command = plan

  assert {
    condition     = cloudflare_workers_custom_domain.address["gsuquet.com"].service == "portfolio" && [for policy in cloudflare_zero_trust_access_application.address["gsuquet.com"].policies : policy.id] == [var.access_policies["internet-open"]]
    error_message = "gsuquet.com must lead to the portfolio, and be open to everyone."
  }
}

run "atrium_and_the_portfolio_deploy_themselves" {
  command = plan

  assert {
    condition     = { for repository, deployment in local.deployments : repository => join(" ", deployment.workers) } == { atrium = "atrium", portfolio = "portfolio" }
    error_message = "Each repository must get a key for its own component."
  }
}
