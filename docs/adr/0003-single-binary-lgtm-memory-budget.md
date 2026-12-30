# ADR-0003: Single-Binary LGTM Stack Within a 3.5 GiB Peak RAM Budget

- **Status:** Accepted
- **Date:** 2026-12-31

## Context
Running full microservice-mode Loki and Tempo (separate distributors, ingesters, queriers, compactors, memcached caches, and MinIO) consumes 6–10 GiB of RAM, causing OOM kills on a 16 GB developer workstation running Docker Desktop.

## Decision
Deploy **Prometheus Operator** (`kube-prometheus-stack`), **Loki SingleBinary**, **Tempo SingleBinary**, **OpenTelemetry Collector**, and **Grafana** with 24-hour local retention, tuned scrape intervals (`15s`), and native OTLP log/trace ingestion (`otlphttp/loki` + `otlp/tempo`).

## Budget Targets
- Steady-state requests: **~1.45 GiB**
- Peak limits (including HPA scale-out to 6 rate-limiter pods): **< 3.50 GiB**

## Trade-offs & Consequences
- Preserves production-grade CRDs (`ServiceMonitor`, `PrometheusRule`, Alertmanager) and full **M+L+T correlation** (`derivedFields`, `tracesToLogsV2`, `tracesToMetrics`) without blowing up local RAM.
- Production deployments should switch Loki and Tempo to distributed/SimpleScalable mode backed by S3 object storage (modeled in `infra/terraform/modules/observability-storage`).
