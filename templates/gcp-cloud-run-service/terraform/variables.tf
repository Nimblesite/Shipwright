# [SWR-SVC-TF-MODULE] Inputs. Nothing here is a secret.

variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "artifact_repo" {
  description = "Artifact Registry Docker repository id."
  type        = string
}

variable "runtime_sa_name" {
  description = "Account id of the service account the Cloud Run revision runs as."
  type        = string
}

variable "runtime_sa_display_name" {
  type    = string
  default = "Cloud Run runtime"
}

variable "runtime_roles" {
  description = "Project roles the runtime identity holds. Keep this minimal."
  type        = set(string)
  default     = ["roles/logging.logWriter", "roles/secretmanager.secretAccessor"]
}

variable "extra_apis" {
  description = "APIs beyond the Cloud Run baseline."
  type        = set(string)
  default     = []
}

variable "deployers" {
  description = "Service account emails allowed to deploy revisions as the runtime identity."
  type        = set(string)
  default     = []
}

variable "secrets" {
  description = "[SWR-SVC-SECRETS] Secret Manager ids to create empty. Values never enter state."
  type        = set(string)
  default     = []
}

variable "image_keep_count" {
  description = "Most recent images kept for rollback."
  type        = number
  default     = 10
}

variable "image_max_age" {
  description = "Older images beyond image_keep_count are deleted."
  type        = string
  default     = "2592000s"
}
