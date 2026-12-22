output "runtime_sa_email" {
  value = google_service_account.runtime.email
}

output "registry" {
  description = "Docker registry prefix for image tags."
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.images.repository_id}"
}

output "secret_ids" {
  value = { for id, secret in google_secret_manager_secret.secret : id => secret.id }
}
