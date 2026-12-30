# ADR-0002: ArgoCD App-of-Apps Pattern with Explicit Sync Waves

- **Status:** Accepted
- **Date:** 2026-12-31

## Context
Deploying observability operators, storage backends, dashboards, and application workloads in arbitrary order causes race conditions (for example, `ServiceMonitor` and `PrometheusRule` CRs failing validation before `kube-prometheus-stack` installs its CRDs, or the rate limiter booting before namespace Pod Security labels and Redis exist).

## Decision
Adopt the **ArgoCD App-of-Apps** pattern (`gitops/bootstrap/root-app.yaml` managing `gitops/apps/*.yaml`) with explicit `argocd.argoproj.io/sync-wave` ordering, automated `prune: true` + `selfHeal: true`, and **multi-source Applications** combining pinned upstream Helm charts with local `values-local.yaml` files.

## Sync Waves
- **Wave 0 (`00-namespaces`):** Namespaces, Pod Security Standards (`restricted` on `ratelimit`), `ResourceQuotas`, `LimitRanges`.
- **Wave 1 (`10`–`15`):** Redis + exporter, `kube-prometheus-stack` (with `ServerSideApply=true` for large CRDs), Loki, Tempo, OpenTelemetry Collector, and Grafana dashboard ConfigMaps.
- **Wave 2 (`20-rate-limiter`):** Custom `charts/rate-limiter` Helm chart consuming the immutable GHCR image tag.

## Trade-offs & Consequences
- Single source of truth in Git with continuous drift reconciliation (`selfHeal`).
- Multi-source ArgoCD Applications require ArgoCD >= 2.6, pinned explicitly in `scripts/up.ps1`.
