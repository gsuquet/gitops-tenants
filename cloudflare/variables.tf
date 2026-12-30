variable "account_id" {
  description = "Cloudflare account identifier (set via TF_VAR_account_id)"
  type        = string
  nullable    = false
}

variable "folder" {
  description = "Folder that holds platform.yaml and projects/"
  type        = string
  default     = ".."
  nullable    = false
}

variable "access_policies" {
  description = "Identifiers of the shared Access policies, from the output zero_trust_access_policy_ids of infra"
  type        = map(string)
  nullable    = false
}

variable "state_encryption_key" {
  description = "Key that encrypts the state and the plan (set via TF_VAR_state_encryption_key)"
  type        = string
  sensitive   = true
  nullable    = false
}

variable "is_test" {
  description = "True in the tests alone, where OpenTofu can neither import nor leave behind what prevent_destroy protects"
  type        = bool
  default     = false
  nullable    = false
}
