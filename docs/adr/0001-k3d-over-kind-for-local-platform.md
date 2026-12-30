# ADR-0001: Choose k3d Over kind for the Local Multi-Node Platform

- **Status:** Accepted
- **Date:** 2026-12-31

## Context
We need a 1-command reproducible multi-node Kubernetes cluster (1 control-plane + 2 workers) running inside Docker Desktop on a 16 GB Windows 11 host alongside ArgoCD, Prometheus Operator, Alertmanager, Grafana, Loki, Tempo, OpenTelemetry Collector, Redis, and `distributed-rate-limiter`.

## Decision
Use **`k3d`** (CNCF-certified `k3s` distribution running in Docker) instead of `kind` (`kubeadm`-based upstream Kubernetes).

## Rationale
- **Memory efficiency:** `k3s` consolidates control-plane components into a single binary, saving roughly 300–500 MiB per node compared to `kind`.
- **Batteries included for autoscaling and routing:** `metrics-server` (required by HPA `autoscaling/v2`) and Traefik Ingress Controller work out of the box without manual TLS/insecure-kubelet patches.
- **Fast bootstrap:** A 3-node cluster boots in ~20–30 seconds and cleanly maps host port `8080` to Traefik via the built-in load balancer container.
- **Zero lock-in:** Every workload manifest, Helm chart, NetworkPolicy, PDB, HPA, ServiceMonitor, and PrometheusRule remains 100% standard Kubernetes YAML portable to EKS, GKE, or AKS.

## Trade-offs & Consequences
- `k3d` disables/omits standalone `etcd`, `kube-proxy`, `kube-scheduler`, and `kube-controller-manager` scrape targets, so those default monitors are turned off in `kube-prometheus-values.yaml`.
- Organizations requiring upstream `kubeadm` parity in CI can swap the cluster layer without modifying `charts/` or `gitops/`.
