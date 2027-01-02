locals {
  platform_repositories = ["gitops-platform", "gitops-tenants", "helm-charts", "infra"]
  github_actions_app_id = 15368

  repositories = {
    for path in setintersection(keys(local.files), local.folders.repositories) : local.file_name[path] => {
      description = try(tostring(local.files[path].spec.description), "")
      visibility  = try(tostring(local.files[path].spec.visibility), "private")
      checks      = try(toset(local.files[path].spec.checks), [])
    }
  }

  ruled = { for name, repository in local.repositories : name => repository if repository.visibility == "public" || var.private_rules }
}

resource "github_repository" "tenant" {
  for_each = local.repositories

  name        = each.key
  description = each.value.description
  visibility  = each.value.visibility
  auto_init   = true

  has_issues   = true
  has_projects = false
  has_wiki     = false

  allow_squash_merge     = true
  allow_rebase_merge     = false
  allow_merge_commit     = false
  allow_auto_merge       = contains(keys(local.ruled), each.key)
  delete_branch_on_merge = true

  archive_on_destroy = true

  dynamic "security_and_analysis" {
    for_each = each.value.visibility == "public" ? [true] : []

    content {
      secret_scanning {
        status = "enabled"
      }

      secret_scanning_push_protection {
        status = "enabled"
      }
    }
  }

  lifecycle {
    ignore_changes = [auto_init, has_issues, has_projects, has_wiki, homepage_url, topics]
  }

  depends_on = [terraform_data.files]
}

resource "github_repository_vulnerability_alerts" "tenant" {
  for_each = local.repositories

  repository = github_repository.tenant[each.key].name
  enabled    = true
}

resource "github_actions_repository_permissions" "tenant" {
  for_each = local.repositories

  repository           = github_repository.tenant[each.key].name
  enabled              = true
  allowed_actions      = "all"
  sha_pinning_required = true
}

resource "github_workflow_repository_permissions" "tenant" {
  for_each = local.repositories

  repository                       = github_repository.tenant[each.key].name
  default_workflow_permissions     = "read"
  can_approve_pull_request_reviews = false
}

resource "github_repository_ruleset" "main" {
  for_each = local.ruled

  repository  = github_repository.tenant[each.key].name
  name        = "main"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["refs/heads/main"]
      exclude = []
    }
  }

  rules {
    deletion            = true
    non_fast_forward    = true
    required_signatures = true

    pull_request {
      allowed_merge_methods = ["squash"]
    }

    dynamic "required_status_checks" {
      for_each = length(each.value.checks) > 0 ? [each.value.checks] : []

      content {
        dynamic "required_check" {
          for_each = required_status_checks.value

          content {
            context        = required_check.value
            integration_id = local.github_actions_app_id
          }
        }
      }
    }
  }
}
