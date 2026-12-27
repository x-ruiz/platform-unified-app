# Shared Terragrunt root for platform-unified-app environments (dev now; uat/prod later).
# Generates backend.tf, encryption.tf and provider.tf; no .tf files live under infra/envs.
# State: <env>/<unit> -> uap/<env>/<unit>. The uap/ prefix keeps this platform out of the paths used by
# other platforms in the shared state bucket (e.g. envs/dev belongs to platform-unified-data).

terraform_binary = "tofu"

locals {
  env_parts  = split("/", path_relative_to_include())
  env_name   = local.env_parts[0]
  unit_name  = local.env_parts[1]
  state_path = "uap/${local.env_name}/${local.unit_name}"

  offline_test     = get_env("UAP_GCP_OFFLINE_TEST", "false") == "true"
  region           = get_env("UAP_GCP_REGION", "us-central1")
  state_bucket     = local.offline_test ? "offline-placeholder-bucket" : get_env("UAP_GCP_STATE_BUCKET")
  state_kms_key_id = local.offline_test ? "offline-placeholder-kms-key" : get_env("UAP_GCP_STATE_KMS_KEY_ID")
}

generate "backend" {
  path      = "backend.tf"
  if_exists = "overwrite_terragrunt"
  disable   = local.offline_test
  contents  = <<-EOF
    terraform {
      backend "gcs" {
        bucket = "${local.state_bucket}"
        prefix = "${local.state_path}"
      }
    }
  EOF
}

generate "encryption" {
  path      = "encryption.tf"
  if_exists = "overwrite_terragrunt"
  disable   = local.offline_test
  contents  = <<-EOF
    terraform {
      encryption {
        key_provider "gcp_kms" "state" {
          kms_encryption_key = "${local.state_kms_key_id}"
          key_length         = 32
        }

        method "aes_gcm" "state" {
          keys = key_provider.gcp_kms.state
        }

        state {
          method   = method.aes_gcm.state
          enforced = true
        }

        plan {
          method   = method.aes_gcm.state
          enforced = true
        }
      }
    }
  EOF
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    # Default provider bills workload API quota to the target project.
    provider "google" {
      region                = "${local.region}"
      user_project_override = true
    }

    # Seed-billed alias for project lifecycle, API enablement and the billing budget.
    provider "google" {
      alias                 = "project_factory"
      region                = "${local.region}"
      user_project_override = false
    }
  EOF
}

inputs = merge(
  { region = local.region },
  local.unit_name == "platform" ? {
    folder_id          = local.offline_test ? "123456789012" : get_env("UAP_GCP_PLATFORM_FOLDER_ID")
    billing_account_id = local.offline_test ? "01ABCD-23EFGH-45IJKL" : get_env("UAP_GCP_BILLING_ACCOUNT_ID")
  } : {}
)
