output "mistakes" {
  description = "What the change would lose, one line for each"
  value       = local.mistakes

  precondition {
    condition     = length(local.mistakes) == 0
    error_message = join("\n", local.mistakes)
  }
}
