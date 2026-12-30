output "waits" {
  description = "Addresses that open once their component has its code"
  value       = sort(setsubtract(keys(local.open), keys(local.attached)))
}
