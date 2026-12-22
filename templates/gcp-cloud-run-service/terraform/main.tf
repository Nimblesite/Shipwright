# [SWR-SVC-TF-MODULE] The GCP foundation every Cloud Run service needs:
# APIs, an image registry that cleans itself, a least-privilege runtime
# identity, the deployers that may act as it, and empty secrets.

locals {
  apis = setunion([
    "run.googleapis.com",
    "artifactregistry.googleapis.com",
    "cloudbuild.googleapis.com",
    "secretmanager.googleapis.com",
    "logging.googleapis.com",
  ], var.extra_apis)
}

resource "google_project_service" "api" {
  for_each           = local.apis
  project            = var.project_id
  service            = each.key
  disable_on_destroy = false
}

resource "google_artifact_registry_repository" "images" {
  project       = var.project_id
  repository_id = var.artifact_repo
  location      = var.region
  format        = "DOCKER"
  description   = "${var.artifact_repo} container images"
  depends_on    = [google_project_service.api]

  cleanup_policies {
    id     = "keep-recent"
    action = "KEEP"
    most_recent_versions {
      keep_count = var.image_keep_count
    }
  }
  cleanup_policies {
    id     = "delete-old"
    action = "DELETE"
    condition {
      older_than = var.image_max_age
    }
  }
}

resource "google_service_account" "runtime" {
  project      = var.project_id
  account_id   = var.runtime_sa_name
  display_name = var.runtime_sa_display_name
}

resource "google_project_iam_member" "runtime" {
  for_each = var.runtime_roles
  project  = var.project_id
  role     = each.key
  member   = google_service_account.runtime.member
}

# A deployer may act as this one runtime identity and no other.
resource "google_service_account_iam_member" "deployer" {
  for_each           = var.deployers
  service_account_id = google_service_account.runtime.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${each.key}"
}

resource "google_secret_manager_secret" "secret" {
  for_each  = var.secrets
  project   = var.project_id
  secret_id = each.key
  replication {
    auto {}
  }
  depends_on = [google_project_service.api]
}
