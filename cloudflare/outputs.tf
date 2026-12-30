output "databases" {
  description = "Identifiers of the databases, keyed by name, for the wrangler.jsonc of the component that uses them"
  value       = { for name, database in cloudflare_d1_database.resource : name => database.uuid }
}

output "audiences" {
  description = "Audience tags of the sign-ins in front of the addresses, keyed by address"
  value       = { for address, door in cloudflare_zero_trust_access_application.address : address => door.aud }
}

output "caches" {
  description = "Identifiers of the caches, keyed by name"
  value       = { for name, cache in cloudflare_workers_kv_namespace.resource : name => cache.id }
}

output "connections" {
  description = "Identifiers of the Hyperdrive connections to the databases that run elsewhere, keyed by name"
  value       = { for name, connection in cloudflare_hyperdrive_config.resource : name => connection.id }
}

output "streams" {
  description = "Identifiers of the streams that bring events to the analytics, keyed by name"
  value       = { for name, stream in cloudflare_pipeline_stream.resource : name => stream.id }
}

output "without_secret" {
  description = "Resources that are not made, because their password or the token of Basin is missing"
  value       = local.without_secret
}

output "given" {
  description = "What the files let each Worker bind, keyed by its name and by the kind of the binding, and the identifier of each storage, keyed by kind and name"
  value       = { workers = local.given, ids = local.made_ids }
}
