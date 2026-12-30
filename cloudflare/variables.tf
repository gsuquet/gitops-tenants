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
