output "waits" {
  description = "Addresses that open once their component has its code"
  value       = sort(setsubtract(keys(local.open), keys(local.attached)))
}

output "doors" {
  description = "Identifiers of the Access applications in front of the addresses, keyed by address"
  value       = { for address, door in cloudflare_zero_trust_access_application.address : address => door.id }
}
