output "apps" {
  description = "Per-app coordinates for the app's CI."
  value = {
    for k, a in var.apps : k => {
      deploy_sa_email  = google_service_account.deploy[k].email
      runtime_sa_email = google_service_account.runtime[k].email
      wif_provider     = google_iam_workload_identity_pool_provider.github.name
      registry_url     = local.registry_url
    }
  }
}
