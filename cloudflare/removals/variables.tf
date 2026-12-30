variable "before" {
  description = "Folder that holds the project files before the change"
  type        = string
  nullable    = false
}

variable "after" {
  description = "Folder that holds the project files after the change"
  type        = string
  nullable    = false
}

variable "today" {
  description = "Day of the change, such as 2026-12-30"
  type        = string
  nullable    = false
}
