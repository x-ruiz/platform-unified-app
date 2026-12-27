variable "env" {
  type        = string
  description = "Environment name."

  validation {
    condition     = contains(["dev", "uat", "prod"], var.env)
    error_message = "env must be one of dev, uat, prod."
  }
}

variable "folder_id" {
  type        = string
  description = "Parent folder id, numeric, optionally prefixed with folders/."

  validation {
    condition     = can(regex("^(folders/)?[0-9]+$", var.folder_id))
    error_message = "folder_id must be a numeric folder id."
  }
}

variable "billing_account_id" {
  type        = string
  description = "Billing account id."

  validation {
    condition     = can(regex("^[0-9A-Z]{6}-[0-9A-Z]{6}-[0-9A-Z]{6}$", var.billing_account_id))
    error_message = "billing_account_id must look like XXXXXX-XXXXXX-XXXXXX."
  }
}

variable "region" {
  type        = string
  default     = "us-central1"
  description = "Cloud Run and registry region."

  validation {
    condition     = can(regex("^[a-z]+-[a-z]+[0-9]+$", var.region))
    error_message = "region must be a valid GCP region such as us-central1."
  }
}

variable "registry_keep_count" {
  type        = number
  default     = 10
  description = "Image versions kept per package."

  validation {
    condition     = var.registry_keep_count >= 1 && var.registry_keep_count <= 100 && var.registry_keep_count == floor(var.registry_keep_count)
    error_message = "registry_keep_count must be a whole number from 1 to 100."
  }
}

variable "registry_untagged_days" {
  type        = number
  default     = 7
  description = "Days before untagged images are deleted."

  validation {
    condition     = var.registry_untagged_days >= 1 && var.registry_untagged_days <= 90 && var.registry_untagged_days == floor(var.registry_untagged_days)
    error_message = "registry_untagged_days must be a whole number from 1 to 90."
  }
}

variable "budget_amount" {
  type        = number
  default     = 20
  description = "Monthly budget in whole USD."

  validation {
    condition     = var.budget_amount > 0 && var.budget_amount == floor(var.budget_amount)
    error_message = "budget_amount must be a whole number greater than 0."
  }
}

variable "budget_alert_emails" {
  type        = list(string)
  default     = []
  description = "Emails notified at budget thresholds."

  validation {
    condition     = alltrue([for e in var.budget_alert_emails : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", e))])
    error_message = "budget_alert_emails must contain valid email addresses."
  }
}

variable "smoke_service_enabled" {
  type        = bool
  default     = true
  description = "Deploy the private smoke-test Cloud Run service."
}
