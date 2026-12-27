variable "project_id" {
  type        = string
  description = "Platform project id (from the platform unit)."
}

variable "region" {
  type        = string
  description = "Cloud Run and registry region (from the platform unit)."
}

variable "registry_id" {
  type        = string
  default     = "apps"
  description = "Artifact Registry repository id."
}

variable "apps" {
  type = map(object({
    name              = string
    github_repository = string
    public            = optional(bool, false)
  }))
  default     = {}
  description = "App manifests keyed by file name (without .yaml)."

  validation {
    condition     = alltrue([for k, a in var.apps : can(regex("^[a-z][a-z0-9-]{1,18}[a-z0-9]$", a.name))])
    error_message = "App name must be 3-20 characters: lowercase letters, digits, hyphens, starting with a letter."
  }

  validation {
    condition     = alltrue([for k, a in var.apps : can(regex("^x-ruiz/[A-Za-z0-9._-]+$", a.github_repository))])
    error_message = "github_repository must be x-ruiz/<name>."
  }

  validation {
    condition     = alltrue([for k, a in var.apps : k == a.name]) && length(distinct([for a in values(var.apps) : a.name])) == length(var.apps)
    error_message = "App names must be unique and match their manifest file name."
  }
}
