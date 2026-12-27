mock_provider "google" {
  mock_data "google_project" {
    defaults = { number = "111111111111" }
  }
  mock_resource "google_iam_workload_identity_pool" {
    defaults = { name = "projects/111111111111/locations/global/workloadIdentityPools/github-apps" }
  }
  mock_resource "google_iam_workload_identity_pool_provider" {
    defaults = { name = "projects/111111111111/locations/global/workloadIdentityPools/github-apps/providers/github" }
  }
  mock_resource "google_service_account" {
    defaults = {
      name  = "projects/uap-dev-a1b2/serviceAccounts/mock-sa@uap-dev-a1b2.iam.gserviceaccount.com"
      email = "mock-sa@uap-dev-a1b2.iam.gserviceaccount.com"
    }
  }
}

mock_provider "google" {
  alias = "project_factory"
}

variables {
  project_id = "uap-dev-a1b2"
  region     = "us-central1"
  apps = {
    gre-compass = { name = "gre-compass", github_repository = "x-ruiz/project-gre-compass" }
    notes-app   = { name = "notes-app", github_repository = "x-ruiz/project-notes", public = true }
  }
}

# TC-001 (REQ-01) checked-in manifest planned with both service accounts
run "checked_in_manifest" {
  command = plan

  variables {
    apps = {
      for f in fileset("../../../apps", "*.yaml") :
      trimsuffix(f, ".yaml") => yamldecode(file("../../../apps/${f}"))
    }
  }

  assert {
    condition     = contains(keys(google_service_account.runtime), "gre-compass") && contains(keys(google_service_account.deploy), "gre-compass")
    error_message = "The checked-in example manifest must plan both identities."
  }
}

# TC-002 (REQ-02) runtime SA holds no roles: project-level grants go only to deploy SAs or allUsers
run "runtime_sa_has_no_roles" {
  command = plan

  assert {
    condition     = alltrue([for k, m in google_project_iam_member.deploy_run_developer : m.member == "serviceAccount:${google_service_account.deploy[k].email}"]) && alltrue([for k, m in google_project_iam_member.public_invoker : m.member == "allUsers"]) && alltrue([for k, m in google_artifact_registry_repository_iam_member.deploy_writer : m.member == "serviceAccount:${google_service_account.deploy[k].email}"])
    error_message = "Only deploy identities (or allUsers for public apps) may receive project or registry roles."
  }
}

# TC-003 (REQ-03) trust only for the manifest repository
run "repo_bound_trust" {
  command = plan

  assert {
    condition     = endswith(google_service_account_iam_member.deploy_trust["gre-compass"].member, "/attribute.repository/x-ruiz/project-gre-compass") && google_service_account_iam_member.deploy_trust["gre-compass"].role == "roles/iam.workloadIdentityUser"
    error_message = "Trust must be bound to exactly the manifest repository."
  }
}

# TC-004 (REQ-04) registry writer only
run "registry_writer" {
  command = plan

  assert {
    condition     = google_artifact_registry_repository_iam_member.deploy_writer["gre-compass"].role == "roles/artifactregistry.writer" && google_artifact_registry_repository_iam_member.deploy_writer["gre-compass"].repository == "apps"
    error_message = "Deploy identity must get registry writer on the apps repository."
  }
}

# TC-005 (REQ-05) deploy rights scoped per app
run "scoped_deploy_rights" {
  command = plan

  assert {
    condition     = strcontains(google_project_iam_member.deploy_run_developer["gre-compass"].condition[0].expression, "services/gre-compass") && strcontains(google_project_iam_member.deploy_run_developer["notes-app"].condition[0].expression, "services/notes-app") && !strcontains(google_project_iam_member.deploy_run_developer["gre-compass"].condition[0].expression, "notes-app")
    error_message = "Each deploy identity must be limited to its own services."
  }

  assert {
    condition     = google_service_account_iam_member.deploy_acts_as_runtime["gre-compass"].service_account_id == google_service_account.runtime["gre-compass"].name && google_service_account_iam_member.deploy_acts_as_runtime["gre-compass"].member == "serviceAccount:${google_service_account.deploy["gre-compass"].email}"
    error_message = "Deploy identity may act as its own runtime identity only."
  }
}

# TC-006 / TC-007 (REQ-06) public is opt-in and per app
run "public_is_opt_in" {
  command = plan

  assert {
    condition     = !contains(keys(google_project_iam_member.public_invoker), "gre-compass") && contains(keys(google_project_iam_member.public_invoker), "notes-app") && length(google_project_iam_member.public_invoker) == 1
    error_message = "allUsers invoker must exist only for the app with public: true."
  }
}

# TC-008 (REQ-07) validation
run "reject_bad_repository" {
  command = plan

  variables {
    apps = {
      bad-app = { name = "bad-app", github_repository = "bad" }
    }
  }

  expect_failures = [var.apps]
}

# TC-009 (REQ-08) outputs
run "outputs_per_app" {
  command = plan

  assert {
    condition     = alltrue([for k in ["deploy_sa_email", "runtime_sa_email", "wif_provider", "registry_url"] : contains(keys(output.apps["gre-compass"]), k)]) && output.apps["gre-compass"].registry_url == "us-central1-docker.pkg.dev/uap-dev-a1b2/apps"
    error_message = "Every app must expose deploy, runtime, provider and registry outputs."
  }
}
