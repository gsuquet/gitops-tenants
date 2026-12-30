output "waits" {
  description = "Addresses that open once their component has its code and their domain a zone"
  value       = sort(setsubtract(keys(local.open), keys(local.attached)))
}

output "doors" {
  description = "Identifiers of what makes each address, keyed by address"
  value       = { for address, domain in cloudflare_workers_custom_domain.address : address => { domain = domain.id, sign_in = cloudflare_zero_trust_access_application.address[address].id } }
}
