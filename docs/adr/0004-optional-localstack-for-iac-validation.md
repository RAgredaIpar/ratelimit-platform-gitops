# ADR-0004: Modular Terraform with Optional On-Demand LocalStack

- **Status:** Accepted
- **Date:** 2026-12-31

## Context
We want real Infrastructure-as-Code validation (KMS-encrypted S3 buckets for Loki/Tempo, Secrets Manager credentials, production AWS blueprint) at **$0/month** without paying for AWS accounts or adding ~1.2 GiB of permanent RAM overhead to the daily `k3d` platform cluster.

## Decision
Organize `infra/terraform/` into reusable modules (`observability-storage`, `secrets`) consumed by two environments:
1. **`environments/aws-prod`:** Production reference blueprint validated offline in CI (`terraform fmt`, `terraform validate`, `tflint`, `Trivy`, `Checkov`).
2. **`environments/localstack`:** On-demand local apply target driven by `scripts/localstack-up.ps1`, running an ephemeral `localstack/localstack` container only when explicitly invoked and tearing it down afterward.

## Trade-offs & Consequences
- Keeps the main Kubernetes platform fast, lean, and strictly focused on runtime GitOps/observability.
- Still proves end-to-end `terraform apply` against real AWS-compatible APIs at $0 cost.
