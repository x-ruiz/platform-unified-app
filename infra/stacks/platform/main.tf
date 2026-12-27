locals {
  parent = startswith(var.folder_id, "folders/") ? var.folder_id : "folders/${var.folder_id}"

  mandatory_labels = {
    platform   = "unified-app"
    env        = var.env
    managed_by = "opentofu"
  }

  platform_apis = toset([
    "run.googleapis.com",
    "artifactregistry.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "serviceusage.googleapis.com",
    "billingbudgets.googleapis.com",
    "monitoring.googleapis.com",
  ])
}

resource "random_id" "project_suffix" {
  byte_length = 2
}

# Project lifecycle and API enablement use the seed-billed alias so a brand-new project (which has no
# APIs yet) never hits a chicken-and-egg SERVICE_DISABLED error.
resource "google_project" "platform" {
  provider = google.project_factory

  name                = "UAP ${upper(var.env)}"
  project_id          = "uap-${var.env}-${random_id.project_suffix.hex}"
  folder_id           = local.parent
  billing_account     = var.billing_account_id
  auto_create_network = false
  deletion_policy     = "PREVENT"
  labels              = local.mandatory_labels
}

resource "google_project_service" "apis" {
  provider = google.project_factory
  for_each = local.platform_apis

  project                    = google_project.platform.project_id
  service                    = each.value
  disable_on_destroy         = false
  disable_dependent_services = false
}

resource "google_artifact_registry_repository" "apps" {
  project       = google_project.platform.project_id
  location      = var.region
  repository_id = "apps"
  format        = "DOCKER"
  description   = "Container images for apps deployed on the unified app platform."
  labels        = local.mandatory_labels

  cleanup_policy_dry_run = false

  cleanup_policies {
    id     = "keep-recent-versions"
    action = "KEEP"
    most_recent_versions {
      keep_count = var.registry_keep_count
    }
  }

  cleanup_policies {
    id     = "delete-old-untagged"
    action = "DELETE"
    condition {
      tag_state  = "UNTAGGED"
      older_than = "${var.registry_untagged_days * 86400}s"
    }
  }

  depends_on = [google_project_service.apis]
}

# The smoke service proves Cloud Run works end to end. It is private (no invoker binding) and runs
# as a dedicated identity with no roles.
resource "google_service_account" "smoke_runtime" {
  count = var.smoke_service_enabled ? 1 : 0

  project      = google_project.platform.project_id
  account_id   = "smoke-runtime"
  display_name = "Smoke service runtime"

  depends_on = [google_project_service.apis]
}

resource "google_cloud_run_v2_service" "smoke" {
  count = var.smoke_service_enabled ? 1 : 0

  project             = google_project.platform.project_id
  location            = var.region
  name                = "hello"
  deletion_protection = false
  labels              = local.mandatory_labels

  template {
    service_account = google_service_account.smoke_runtime[0].email

    scaling {
      min_instance_count = 0
      max_instance_count = 1
    }

    containers {
      image = "us-docker.pkg.dev/cloudrun/container/hello"

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_monitoring_notification_channel" "budget_email" {
  for_each = toset(var.budget_alert_emails)

  project      = google_project.platform.project_id
  display_name = "Budget alert ${each.value}"
  type         = "email"
  labels       = { email_address = each.value }

  depends_on = [google_project_service.apis]
}

resource "google_billing_budget" "platform" {
  provider = google.project_factory

  billing_account = var.billing_account_id
  display_name    = "uap-${var.env}-budget"

  budget_filter {
    projects = ["projects/${google_project.platform.number}"]
  }

  amount {
    specified_amount {
      currency_code = "USD"
      units         = tostring(var.budget_amount)
    }
  }

  threshold_rules { threshold_percent = 0.5 }
  threshold_rules { threshold_percent = 0.9 }
  threshold_rules { threshold_percent = 1.0 }

  all_updates_rule {
    monitoring_notification_channels = [for c in google_monitoring_notification_channel.budget_email : c.id]
    disable_default_iam_recipients   = false
  }

  depends_on = [google_project_service.apis]
}
