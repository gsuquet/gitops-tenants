output "databases" {
  description = "Identifiers of the databases, keyed by name, for the wrangler.jsonc of the component that uses them"
  value       = { for name, database in cloudflare_d1_database.resource : name => database.uuid }
}

output "audiences" {
  description = "Audience tags of the sign-ins in front of the addresses, keyed by address"
  value       = { for address, door in cloudflare_zero_trust_access_application.address : address => door.aud }
}
