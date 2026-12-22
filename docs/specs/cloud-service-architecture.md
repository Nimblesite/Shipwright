# Nimblesite Cloud Service Architecture Spec

```
Spec prefix: SWR-SVC-*
Status: Draft
Adopters: NimblesiteAgenticPlatform (NAP), osprey-packages registry, TradiSite
```

## [SWR-SVC-PURPOSE] Purpose

Every Nimblesite product that runs a hosted service has the same repo shape, the same deploy pieces and the same Terraform. An engineer who knows one repo knows all of them. A reviewer can check any repo against the same list.

## [SWR-SVC-LAYOUT] Repo layout

```
<repo>/
  src/
    <app>/              code, one folder per deployable or library
    <app>/ops/          everything that deploys <app> (see [SWR-SVC-OPS])
    scripts/            developer tooling only, never deploy logic
  tests/                suites that span apps
  docs/specs/ docs/plans/
  Makefile  README.md  AGENTS.md  coverage-thresholds.json
```

- All code lives under `src/`. The root holds only build entry points, repo config and docs.
- A repo with one service may use `src/ops/` for it. A repo with several uses `src/<app>/ops/`.

## [SWR-SVC-OPS] The ops folder

The reference implementation is osprey-packages `src/manager/ops/`. Copy its layout. Repos do not keep their own variants.

| Path | What |
| --- | --- |
| `terraform/` | Every GCP and Cloudflare resource the service needs ([SWR-SVC-TF-ROOT]) |
| `cloudflare/edge.js` | The transport-only Worker ([SWR-SVC-EDGE]) |
| `README.md` | A mermaid topology diagram, a path table that matches this one, what is generated, and the operator runbook |
| `deploy.sh` | The operator command behind `make deploy`, for steps Terraform cannot express, such as pushing operator-held secret values |
| `Dockerfile`, `cloudbuild.yaml` | The image build and the revision rollout |
| `supabase/` | Database logins and grants, when the service uses Supabase |

## [SWR-SVC-TF-ROOT] The Terraform root

```
terraform/
  versions.tf    terraform, google ~> 7.0, cloudflare, random; `backend "gcs" {}`; provider blocks
  variables.tf   inputs; nothing secret
  gcp.tf         `module "foundation"` ([SWR-SVC-TF-MODULE]) plus app-specific resources
  secrets.tf     Terraform-generated credentials and their Secret Manager versions ([SWR-SVC-SECRETS])
  edge.tf        Cloudflare Worker, routes and DNS ([SWR-SVC-EDGE])
  identity.tf    GitHub Workload Identity Federation for CI deploys ([SWR-SVC-IDENTITY])
  alerts.tf      Cloud Run alert policies ([SWR-SVC-ALERTS])
  imports.tf     import blocks that adopt resources created before Terraform
  .terraform.lock.hcl   committed, locked for linux_amd64 and darwin_arm64
```

- Pin `required_version = ">= 1.7, < 2.0.0"`, `google ~> 7.0`, `cloudflare` at an exact version and `random ~> 3.7`.
- Every file opens with a comment naming the spec IDs it implements.
- One concern per file. Further concerns get their own file (`migration.tf`, `quarantine.tf`).

## [SWR-SVC-EDGE] Edge

- Cloudflare stays on the free plan. The path is Cloudflare, then a Worker, then the Cloud Run `run.app` URL. There is no GCP load balancer.
- The Worker redirects to HTTPS and enforces TLS 1.2 or later. It rate-limits per IP through a `ratelimit` binding, overwrites `X-Edge-Secret`, and fetches the origin, which also sets the Host header Cloud Run needs.
- The service refuses any request without the edge secret, except its health probe.
- Worker-only hostnames are proxied `AAAA 100::` records. Each hostname gets a `cloudflare_workers_route`.
- The edge secret is a `random_password`, bound to the Worker as `secret_text` and to the service through Secret Manager. To rotate it, run `terraform apply -replace=random_password.edge_secret` and then roll a new revision.

## [SWR-SVC-IDENTITY] Deploy identity

- CI deploys through GitHub Workload Identity Federation, with no service account keys.
- The provider's condition pins the repository and owner IDs and the protected environment, matching GitHub's immutable `sub` claim.

## [SWR-SVC-ALERTS] Alerts

- Every service has a Cloud Run alert for a 5xx rate of 1% or more over 15 minutes, and one for p95 latency over 15 minutes.
- The latency threshold is the `latency_p95_ms` variable. It defaults to 1000 ms. A service whose requests wait on model calls sets its own value and says why in the variable's description.
- Alerts need `monitoring.googleapis.com` enabled.

## [SWR-SVC-TF-STATE] State

- Remote state lives in `gs://<project>-<app>-tfstate`, with uniform access, public access prevention and object versioning.
- The prefix is the environment, for example `production`.
- The backend block is empty. `init` passes `-backend-config=bucket=…` and `-backend-config=prefix=…`.
- Read access to the state bucket is secret access.

## [SWR-SVC-TF-MODULE] The shared module

`templates/gcp-cloud-run-service/terraform` declares the foundation every Cloud Run service needs:

- the Cloud Run baseline APIs;
- an Artifact Registry repository that keeps the last 10 images and deletes the rest after 30 days;
- a runtime service account holding only `logging.logWriter` and `secretmanager.secretAccessor` by default;
- `iam.serviceAccountUser` on that one account for each deployer;
- empty Secret Manager secrets.

Apps consume it by git source pinned to a Shipwright tag. Apps never copy it:

```hcl
module "foundation" {
  source          = "git::https://github.com/Nimblesite/Shipwright.git//templates/gcp-cloud-run-service/terraform?ref=<tag>"
  project_id      = var.project_id
  region          = var.region
  artifact_repo   = var.artifact_repo
  runtime_sa_name = var.runtime_sa_name
  deployers       = local.deployers
  secrets         = toset(jsondecode(file("${path.module}/secrets.json")))
}
```

## [SWR-SVC-SECRETS] Secrets

- Terraform generates every credential it can (`random_password`): edge secrets and database login passwords. It writes them as pinned Secret Manager versions, which Cloud Run mounts read-only.
- Only third-party credentials are held by the operator, such as Cloudflare tokens, the database owner password and OAuth clients. `deploy.sh` pushes them as versions outside Terraform.
- The secret inventory is one file (`secrets.json`) read by Terraform and by the tests that check the deploy bindings.

## [SWR-SVC-APPLY] Apply

- `make infra-check` runs `fmt -check`, `init -backend=false` and `validate`. It needs no credentials and runs in CI's analyse phase.
- `make infra-plan` and `make infra-apply` init against the state bucket and then plan or apply.
- Apply reconciles the cloud to the code: it changes only what differs and destroys what the code no longer declares. Review the plan before every apply that destroys anything.
- Image rollouts are not Terraform's job. The service resource, where Terraform owns it, ignores image changes, and CI rolls revisions by digest.
