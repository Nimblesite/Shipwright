# `templates/gcp-cloud-run-service`

The standard GCP foundation for a Nimblesite Cloud Run service. The layout, state and apply rules are in [cloud-service-architecture](../../docs/specs/cloud-service-architecture.md) (`SWR-SVC-*`).

## Files

- `terraform/`: the module. Consume it by git source pinned to a Shipwright tag ([SWR-SVC-TF-MODULE]). Never copy it.

## Adopt it

1. Create `src/<app>/ops/terraform/` with the [SWR-SVC-TF-ROOT] files: `versions.tf`, `variables.tf`, `gcp.tf`, `secrets.tf`, `edge.tf`, `identity.tf` and `alerts.tf`. Copy each one's shape from osprey-packages `src/manager/ops/terraform/`.
2. In `versions.tf`, declare `backend "gcs" {}` and the `google` provider with `project` and `region`.
3. In `gcp.tf`, call `module "foundation"` as the spec shows, then add app-only resources beside it.
4. If the resources already exist, add `imports.tf` with `import` blocks targeting `module.foundation.<resource>`.
5. Create the state bucket once:

   ```sh
   gcloud storage buckets create gs://<project>-<app>-tfstate --location=<region> \
     --uniform-bucket-level-access --public-access-prevention
   gcloud storage buckets update gs://<project>-<app>-tfstate --versioning
   ```

6. Add `infra-check`, `infra-plan` and `infra-apply` to the Makefile ([SWR-SVC-APPLY]), and run `infra-check` in CI.
