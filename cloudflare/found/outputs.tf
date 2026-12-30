output "workers" {
  description = "Names of all Workers"
  value       = toset([for worker in data.cloudflare_workers.all.result : worker.name])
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
