mock_provider "random" {
  mock_resource "random_id" {
    defaults = { hex = "a1b2" }
  }
}

mock_provider "google" {
  mock_resource "google_cloud_run_v2_service" {
    defaults = { uri = "https://hello-abc123-uc.a.run.app" }
  }
}

mock_provider "google" {
  alias = "project_factory"
  mock_resource "google_project" {
    defaults = {
      number = "111111111111"
    }
  }
}

variables {
  env                = "dev"
  folder_id          = "123456789012"
  billing_account_id = "01ABCD-23EFGH-45IJKL"
}

# TC-002 (REQ-02)
run "hardened_project" {
  command = plan

  assert {
    condition     = google_project.platform.folder_id == "folders/123456789012" && google_project.platform.auto_create_network == false && google_project.platform.deletion_policy == "PREVENT" && google_project.platform.labels["platform"] == "unified-app" && google_project.platform.labels["env"] == "dev" && google_project.platform.labels["managed_by"] == "opentofu"
    error_message = "Project must be in the folder, have no default network, PREVENT and mandatory labels."
  }
}

# TC-003 (REQ-03)
run "required_apis" {
  command = plan

  assert {
    condition     = length(google_project_service.apis) == 8 && alltrue([for a in ["run", "artifactregistry", "iam", "iamcredentials", "cloudresourcemanager", "serviceusage", "billingbudgets", "monitoring"] : contains(keys(google_project_service.apis), "${a}.googleapis.com")])
    error_message = "Every required API must be enabled."
  }
}

# TC-004 (REQ-04, REQ-05)
run "registry_with_cleanup" {
  command = plan

  assert {
    condition     = google_artifact_registry_repository.apps.format == "DOCKER" && google_artifact_registry_repository.apps.repository_id == "apps" && length(google_artifact_registry_repository.apps.cleanup_policies) == 2 && google_artifact_registry_repository.apps.cleanup_policy_dry_run == false
    error_message = "Docker repo apps must have both cleanup policies enforced."
  }

  assert {
    condition     = one([for p in google_artifact_registry_repository.apps.cleanup_policies : p.most_recent_versions[0].keep_count if p.action == "KEEP"]) == 10 && one([for p in google_artifact_registry_repository.apps.cleanup_policies : p.condition[0].older_than if p.action == "DELETE"]) == "604800s"
    error_message = "Cleanup defaults must keep 10 versions and delete untagged after 7 days."
  }
}

# TC-005 (REQ-06)
run "smoke_service_private" {
  command = plan

  assert {
    condition     = length(google_cloud_run_v2_service.smoke) == 1 && google_cloud_run_v2_service.smoke[0].template[0].scaling[0].max_instance_count == 1 && google_cloud_run_v2_service.smoke[0].template[0].scaling[0].min_instance_count == 0
    error_message = "Smoke service must scale 0..1."
  }
}

# TC-006 (REQ-06)
run "smoke_service_disabled" {
  command = plan

  variables {
    smoke_service_enabled = false
  }

  assert {
    condition     = length(google_cloud_run_v2_service.smoke) == 0 && length(google_service_account.smoke_runtime) == 0 && output.smoke_service_url == null
    error_message = "Disabled smoke service must plan nothing and output null."
  }
}

# TC-007 (REQ-07)
run "budget_thresholds_and_emails" {
  command = plan

  variables {
    budget_alert_emails = ["a@example.com", "b@example.com"]
  }

  assert {
    condition     = length(google_billing_budget.platform.threshold_rules) == 3 && length(google_monitoring_notification_channel.budget_email) == 2
    error_message = "Budget must have three thresholds and one channel per email."
  }
}

# TC-008 (REQ-08)
run "reject_invalid_env" {
  command = plan

  variables {
    env = "staging"
  }

  expect_failures = [var.env]
}
