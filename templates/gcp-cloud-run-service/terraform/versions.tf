# [SWR-SVC-TF-MODULE] A module, never a root: the consuming app owns the
# backend and the provider block (see ../README.md).
terraform {
  required_version = ">= 1.7, < 2.0.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
  }
}
