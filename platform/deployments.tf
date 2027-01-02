locals {
  individual_workers_editor = "7e79ec33834341f28dd431ab73884400"

  deployed = {
    for name, component in local.components : name => component
    if component.repository != null && !component.is_retired
  }
  deployments = {
    for repository in distinct([for component in values(local.deployed) : component.repository]) : repository => {
      workers  = [for name, component in local.deployed : name if component.repository == repository]
      is_ruled = !contains(keys(local.repositories), repository) || contains(keys(local.ruled), repository)
    }
  }

  deployment_secret_names = ["ACCESS_CLIENT_ID", "ACCESS_CLIENT_SECRET", "CLOUDFLARE_API_TOKEN"]
  deployment_secrets = {
    for pair in setproduct(keys(local.deployments), local.deployment_secret_names) : "${pair[0]}/${pair[1]}" => { repository = pair[0], name = pair[1] }
  }
  deployment_values = {
    for repository in keys(local.deployments) : repository => {
      ACCESS_CLIENT_ID     = cloudflare_zero_trust_access_service_token.deployment[repository].client_id
      ACCESS_CLIENT_SECRET = cloudflare_zero_trust_access_service_token.deployment[repository].client_secret
      CLOUDFLARE_API_TOKEN = cloudflare_account_token.deployment[repository].value
    }
  }
}

resource "cloudflare_account_token" "deployment" {
  provider = cloudflare.token_maker
  for_each = local.deployments

  account_id = var.account_id
  name       = "deploy ${each.key}"

  policies = [{
    effect            = "allow"
    permission_groups = [{ id = local.individual_workers_editor }]
    resources = jsonencode({
      "com.cloudflare.api.account.${var.account_id}" = {
        for name in each.value.workers : "com.cloudflare.edge.worker.script.${cloudflare_worker.component[name].id}" => "*"
      }
    })
  }]
}

resource "cloudflare_zero_trust_access_service_token" "deployment" {
  for_each = local.deployments

  account_id = var.account_id
  name       = "deploy ${each.key}"
  duration   = "8760h"

  depends_on = [terraform_data.files]
}

resource "cloudflare_zero_trust_access_policy" "deployment" {
  for_each = local.deployments

  account_id = var.account_id
  name       = "deploy ${each.key}"
  decision   = "non_identity"
  include    = [{ service_token = { token_id = cloudflare_zero_trust_access_service_token.deployment[each.key].id } }]
}

resource "github_repository_environment" "production" {
  for_each = { for name, deployment in local.deployments : name => deployment if deployment.is_ruled }

  repository  = contains(keys(local.repositories), each.key) ? github_repository.tenant[each.key].name : each.key
  environment = "production"

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "main" {
  for_each = github_repository_environment.production

  repository     = each.value.repository
  environment    = each.value.environment
  branch_pattern = "main"
}

resource "github_actions_environment_secret" "deployment" {
  for_each = { for key, secret in local.deployment_secrets : key => secret if local.deployments[secret.repository].is_ruled }

  repository  = github_repository_environment_deployment_policy.main[each.value.repository].repository
  environment = "production"
  secret_name = each.value.name
  value       = local.deployment_values[each.value.repository][each.value.name]
}

resource "github_actions_environment_variable" "account" {
  for_each = github_repository_environment.production

  repository    = each.value.repository
  environment   = each.value.environment
  variable_name = "CLOUDFLARE_ACCOUNT_ID"
  value         = var.account_id
}

resource "github_actions_secret" "deployment" {
  for_each = { for key, secret in local.deployment_secrets : key => secret if !local.deployments[secret.repository].is_ruled }

  repository  = github_repository.tenant[each.value.repository].name
  secret_name = each.value.name
  value       = local.deployment_values[each.value.repository][each.value.name]
}

resource "github_actions_variable" "account" {
  for_each = { for name, deployment in local.deployments : name => deployment if !deployment.is_ruled }

  repository    = github_repository.tenant[each.key].name
  variable_name = "CLOUDFLARE_ACCOUNT_ID"
  value         = var.account_id
}
