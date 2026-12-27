locals {
  registry_url = "${var.region}-docker.pkg.dev/${var.project_id}/${var.registry_id}"
  public_apps  = { for k, a in var.apps : k => a if a.public }
}

data "google_project" "this" {
  project_id = var.project_id
}

# Workload identity federation needs the Security Token Service API in the pool's project.
resource "google_project_service" "sts" {
  provider = google.project_factory

  project            = var.project_id
  service            = "sts.googleapis.com"
  disable_on_destroy = false
}

resource "google_iam_workload_identity_pool" "github_apps" {
  project                   = var.project_id
  workload_identity_pool_id = "github-apps"
  display_name              = "GitHub app deploys"

  depends_on = [google_project_service.sts]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.github_apps.workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  display_name                       = "GitHub OIDC"

  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
  }

  # Only repositories owned by x-ruiz can mint tokens at all; per-app binding narrows to one repo.
  attribute_condition = "assertion.repository_owner == 'x-ruiz'"

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account" "runtime" {
  for_each = var.apps

  project      = var.project_id
  account_id   = "${each.value.name}-runtime"
  display_name = "${each.value.name} runtime"
}

resource "google_service_account" "deploy" {
  for_each = var.apps

  project      = var.project_id
  account_id   = "${each.value.name}-deploy"
  display_name = "${each.value.name} deploy"
}

# Only the manifest's repository can act as the app's deploy identity.
resource "google_service_account_iam_member" "deploy_trust" {
  for_each = var.apps

  service_account_id = google_service_account.deploy[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github_apps.name}/attribute.repository/${each.value.github_repository}"
}

resource "google_artifact_registry_repository_iam_member" "deploy_writer" {
  for_each = var.apps

  project    = var.project_id
  location   = var.region
  repository = var.registry_id
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.deploy[each.key].email}"
}

# Deploy rights are limited to services whose name starts with the app name.
resource "google_project_iam_member" "deploy_run_developer" {
  for_each = var.apps

  project = var.project_id
  role    = "roles/run.developer"
  member  = "serviceAccount:${google_service_account.deploy[each.key].email}"

  condition {
    title       = "${each.value.name}-services-only"
    description = "Limit ${each.value.name} deploys to its own Cloud Run services."
    expression  = "resource.name.startsWith(\"projects/${var.project_id}/locations/${var.region}/services/${each.value.name}\")"
  }
}

resource "google_service_account_iam_member" "deploy_acts_as_runtime" {
  for_each = var.apps

  service_account_id = google_service_account.runtime[each.key].name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${google_service_account.deploy[each.key].email}"
}

# Public access is an explicit opt-in per app and covers only that app's services.
resource "google_project_iam_member" "public_invoker" {
  for_each = local.public_apps

  project = var.project_id
  role    = "roles/run.invoker"
  member  = "allUsers"

  condition {
    title       = "${each.value.name}-public"
    description = "Unauthenticated access to ${each.value.name} services only."
    expression  = "resource.name.startsWith(\"projects/${var.project_id}/locations/${var.region}/services/${each.value.name}\")"
  }
}
