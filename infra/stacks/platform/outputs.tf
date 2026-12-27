output "project_id" {
  description = "Generated project id."
  value       = google_project.platform.project_id
}

output "region" {
  description = "Region for Cloud Run and the registry."
  value       = var.region
}

output "registry_url" {
  description = "Docker registry path."
  value       = "${var.region}-docker.pkg.dev/${google_project.platform.project_id}/${google_artifact_registry_repository.apps.repository_id}"
}

output "smoke_service_url" {
  description = "Smoke service URL, or null when disabled."
  value       = var.smoke_service_enabled ? google_cloud_run_v2_service.smoke[0].uri : null
}
