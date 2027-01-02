variable "account_id" {
  description = "Cloudflare account identifier (set via TF_VAR_account_id)"
  type        = string
  nullable    = false
}

variable "token_maker" {
  description = "Cloudflare token that makes the token of each repository, and that only a person can create (set via TF_VAR_token_maker)"
  type        = string
  nullable    = false
  sensitive   = true
}

variable "database_passwords" {
  description = "JSON object with the password of each database that Hyperdrive reaches, keyed by the name of the resource (set via TF_VAR_database_passwords)"
  type        = string
  default     = "{}"
  nullable    = false
  sensitive   = true
}

variable "catalog_token" {
  description = "R2 token with which Basin writes the events of every analytics (set via TF_VAR_catalog_token)"
  type        = string
  default     = ""
  nullable    = false
  sensitive   = true
}

variable "folder" {
  description = "Folder that holds platform.yaml, types/ and projects/"
  type        = string
  default     = ".."
  nullable    = false
}

variable "access_policies" {
  description = "Identifiers of the shared Access policies, from the output zero_trust_access_policy_ids of infra"
  type        = map(string)
  nullable    = false
}

variable "github_owner" {
  description = "GitHub account that owns the repositories of the tenants"
  type        = string
  default     = "gsuquet"
  nullable    = false
}

variable "private_rules" {
  description = "The plan of the GitHub account has rules and environments for private repositories"
  type        = bool
  default     = false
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
