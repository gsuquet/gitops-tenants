terraform {
  required_version = "1.17.3"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "5.30.0"
    }
  }
}

variable "account_id" {
  description = "Cloudflare account identifier"
  type        = string
  nullable    = false
}

data "cloudflare_workers" "all" {
  account_id = var.account_id
}

data "cloudflare_zones" "all" {
  account = { id = var.account_id }
}

data "cloudflare_zero_trust_access_policies" "all" {
  account_id = var.account_id
}

data "cloudflare_d1_databases" "all" {
  account_id = var.account_id
}

data "cloudflare_workers_custom_domains" "all" {
  account_id = var.account_id
}

output "workers" {
  description = "Identifiers of all Workers, keyed by name"
  value       = { for worker in data.cloudflare_workers.all.result : worker.name => worker.id }
}

output "addresses" {
  description = "Addresses that lead to a Worker: identifier, Worker and zone, keyed by address"
  value = {
    for address in data.cloudflare_workers_custom_domains.all.result : address.hostname => {
      id   = address.id
      to   = address.service
      zone = address.zone_id
    }
  }
}

output "deployed" {
  description = "Names of the Workers that have code"
  value       = toset([for worker in data.cloudflare_workers.all.result : worker.name if worker.deployed_on != null])
}

output "zones" {
  description = "Zone identifiers, keyed by domain"
  value       = { for zone in data.cloudflare_zones.all.result : zone.name => zone.id }
}

output "policies" {
  description = "Identifiers of the reusable Access policies, keyed by name"
  value       = { for policy in data.cloudflare_zero_trust_access_policies.all.result : policy.name => policy.id }
}

output "databases" {
  description = "Identifiers of all D1 databases, keyed by name"
  value       = { for database in data.cloudflare_d1_databases.all.result : database.name => database.uuid }
}
