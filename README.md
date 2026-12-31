# ratelimit-platform-gitops

[![DevSecOps CI](https://github.com/RAgredaIpar/ratelimit-platform-gitops/actions/workflows/ci.yml/badge.svg)](https://github.com/RAgredaIpar/ratelimit-platform-gitops/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Kubernetes](https://img.shields.io/badge/Kubernetes-k3d%20%2F%20k3s-326CE5?logo=kubernetes&logoColor=white)
![ArgoCD](https://img.shields.io/badge/GitOps-ArgoCD%20v3.6-EF7B4D?logo=argo&logoColor=white)
![Helm](https://img.shields.io/badge/Helm-Chart-0F1689?logo=helm&logoColor=white)
![Grafana LGTM](https://img.shields.io/badge/Observability-LGTM%20%2B%20OTel-F46800?logo=grafana&logoColor=white)
![Terraform](https://img.shields.io/badge/IaC-Terraform%20%2B%20LocalStack-7B42BC?logo=terraform&logoColor=white)

A **$0/month**, 1-command reproducible **Platform Engineering, GitOps, Correlated LGTM Observability, and DevSecOps** platform running a real Go microservice ([`RAgredaIpar/distributed-rate-limiter`](https://github.com/RAgredaIpar/distributed-rate-limiter)) on a multi-node local Kubernetes cluster (`k3d`: 1 server + 2 agents).

All workloads run from an immutable, distroless, non-root image published to GitHub Container Registry and gated by Trivy vulnerability scanning (`ghcr.io/ragredaipar/distributed-rate-limiter:sha-99b6796`, UID `65532`, `0 CRITICAL/HIGH` CVEs). Every Kubernetes manifest, Helm chart, NetworkPolicy, PDB, HPA, ServiceMonitor, and PrometheusRule is standard CNCF YAML portable to EKS, GKE, or AKS.

---

## Architecture

```mermaid
flowchart TB
  Client["k6 / Browser Client"] -->|"HTTP :8080 (*.localhost)"| LB["k3d Load Balancer + Traefik Ingress"]

  subgraph K3D["k3d Cluster (1 Server + 2 Agents)"]
    subgraph ArgoNS["Namespace: argocd"]
      Argo["ArgoCD v3.6 (App-of-Apps, Sync Waves 0 / 1 / 2)"]
    end

    subgraph AppNS["Namespace: ratelimit (PSS: restricted)"]
      RL["distributed-rate-limiter (Go 1.26, HPA 2-6, PDB, NetPol)"]
      Redis["Redis 7.4 + redis_exporter"]
      RL -->|"Lua Lease :6379"| Redis
    end

    subgraph ObsNS["Namespace: observability (PSS: privileged for logs)"]
      Prom["Prometheus Operator + Alertmanager"]
      OTel["OpenTelemetry Collector DaemonSet"]
      Loki["Loki 3.x (SingleBinary + 2Gi PVC)"]
      Tempo["Tempo 2.9 (SingleBinary, OTLP :4317)"]
      Grafana["Grafana 13.4 (Dashboards + M+L+T Links)"]
      OTel -->|"OTLP HTTP logs"| Loki
      OTel -->|"OTLP gRPC traces"| Tempo
      Prom --> Grafana
      Loki --> Grafana
      Tempo --> Grafana
    end
  end

  LB --> RL
  LB --> Grafana
  LB --> Argo
  RL -.->|"GET /metrics (ServiceMonitor)"| Prom
  Redis -.->|"GET /metrics :9121"| Prom
  RL -->|"OTLP gRPC traces"| OTel
  RL -->|"JSON slog stdout (trace_id)"| OTel
  Argo -.->|"Reconcile / Self-Heal"| AppNS
  Argo -.->|"Reconcile / Self-Heal"| ObsNS

  subgraph CI["GitHub Actions DevSecOps CI ($0)"]
    Lint["yamllint + Helm + kubeconform"]
    Sec["Trivy + Checkov 3.x"]
    TF["Terraform fmt/validate + tflint"]
    Smoke["Live k3d Smoke Test (200 -> 429)"]
  end
```

---

## 1-Command Quickstart

### Prerequisites
- Windows 11 with PowerShell 5.1+
- **Docker Desktop** with **>= 5–6 GB RAM** allocated (Hyper-V or WSL 2)
- Local CLIs: `k3d`, `kubectl`, `helm` *(optional: `terraform`, `trivy`)*

### Bring Up, Verify & Tear Down
```powershell
# 1. Bootstrap k3d (3 nodes), ArgoCD, App-of-Apps LGTM stack, Redis, and rate-limiter
.\scripts\up.ps1

# 2. Verify ArgoCD health, /healthz, /metrics, 200 -> 429 throttling, and Prometheus readiness
.\scripts\smoke-test.ps1

# 3. Run load & resilience suites (k6 runs inside Docker; no local install needed)
docker run --rm -v "${PWD}\tests\k6:/scripts" grafana/k6:latest run /scripts/baseline.js
docker run --rm -v "${PWD}\tests\k6:/scripts" grafana/k6:latest run /scripts/hpa-stress.js
.\tests\chaos\redis-outage.ps1
.\tests\chaos\pod-kill.ps1

# 4. Tear down cluster and reclaim host RAM
.\scripts\down.ps1
```

> **Windows PowerShell note:** Modern browsers (Chrome, Edge, Brave) resolve `*.localhost` natively to `127.0.0.1`. For PowerShell `Invoke-WebRequest`, target `http://127.0.0.1:8080` with an explicit `Host` header (e.g., `-Headers @{ Host = 'ratelimit.localhost' }`).

### Local Service Endpoints

| Service | URL | Credentials / Notes |
| --- | --- | --- |
| **Rate Limiter API** | `http://ratelimit.localhost:8080` | `GET /healthz`, `GET /metrics`, `POST /v1/check` |
| **Grafana LGTM** | `http://grafana.localhost:8080` | `admin` / `prom-operator` (2 dashboards pre-provisioned) |
| **ArgoCD UI** | `http://argocd.localhost:8080` | `admin` / decode `argocd-initial-admin-secret` (command below) |

```powershell
# Retrieve initial ArgoCD admin password
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String((kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}')))
```

---

## Live Platform Screenshots

### ArgoCD App-of-Apps (`platform-root` + 8 Managed Applications)
All 9 ArgoCD v3.6.7 Applications reconciled from Git with automated `prune` and `selfHeal`, pinned upstream Helm chart versions, and explicit Sync Waves (`0`: namespaces/PSS/quotas, `1`: Redis + LGTM observability, `2`: `rate-limiter`).

![ArgoCD Applications Dashboard](docs/assets/argocd-topology.png)

### ArgoCD `rate-limiter` Resource Tree
Full workload graph managed by `charts/rate-limiter`: `Service`, `ServiceAccount`, `Deployment` -> `ReplicaSet` -> `Pod` (2+ replicas spread across worker nodes), `HPA (autoscaling/v2)`, `PodDisruptionBudget`, `NetworkPolicy`, `Ingress`, `ServiceMonitor`, and `PrometheusRule`.

![ArgoCD Rate Limiter Resource Tree](docs/assets/argocd-ratelimiter-tree.png)

### Grafana — Golden Signals & Resilience
Live capture spanning baseline traffic, `hpa-stress.js` (**~2.4K req/s peak**, HPA scaling **`2 -> 6 -> 2 -> 3 -> 2`**), and `redis-outage.ps1` (**Circuit Breaker transitioning `closed -> open -> half_open -> closed`** and recovering cleanly).

![Grafana Golden Signals Dashboard](docs/assets/grafana-golden-signals.png)

### Grafana — Platform Health (Redis & Kubernetes)
Redis status (`UP`, `1.51 MiB` used), per-pod CPU spikes across all 6 autoscaled `rate-limiter` replicas, namespace working-set memory (`observability ~1.4 GiB`, `argocd ~500 MiB`, `ratelimit ~50 MiB`), and live Active Prometheus Alerts.

![Grafana Platform Health Dashboard](docs/assets/grafana-platform-health.png)

---

## Live Load, Autoscaling & Chaos Results

All tests were executed locally against the live 3-node `k3d` cluster (5.76 GiB Docker Desktop Hyper-V VM) using containerized `grafana/k6`.

| Scenario | Traffic / Volume | Latency (`p50` / `p95`) | Outcome & Resilience Evidence |
| --- | --- | --- | --- |
| **`baseline.js`** | 14,728 reqs (`244.4 req/s`) | `2.30 ms` / `12.98 ms` | **100.00% checks passed**, `0` HTTP 5xx errors (`p99 = 171.75 ms` spike overlapped Grafana SQLite migration) |
| **`hpa-stress.js`** | 180,862 reqs (`1,191.0 req/s`) | `11.54 ms` / `80.96 ms` | **99.99% checks passed** (`180,861/180,862`, 1 transient 5xx at peak); **HPA scaled `2 -> 4 -> 6` pods in 60s** (`cpu: 51% -> 389%/60%`) |
| **`chaos/redis-outage.ps1`** | 8,564 reqs (`95.0 req/s`) | `2.88 ms` / `7.97 ms` | **100.00% checks passed**, **`0` HTTP 5xx errors**; `RateLimiterCircuitBreakerOpen` **FIRED** in Prometheus; `4,028` `standard` requests failed open (`HTTP 200`, `tierUsed: "fallback"`) vs `4,035` `critical` requests failed closed (`HTTP 429`) |
| **`chaos/pod-kill.ps1`** | 16,615 reqs (`276.8 req/s`) | `2.26 ms` / `6.61 ms` (`p99 = 16.61 ms`) | **99.81% checks passed**, replacement pod scheduled cleanly; `30` transient `502`/`503` (0.18%) during abrupt deletion race — see Failure Modes below |

### Correlated M+L+T Telemetry (Prometheus + Loki + Tempo)
- **Logs (Loki 3.x):** Native OTLP HTTP push via OpenTelemetry Collector with 10 Kubernetes labels (`k8s_namespace_name`, `k8s_pod_name`, `k8s_container_name`, `k8s_deployment_name`, etc.). Actual structured JSON fallback log emitted during the Redis outage test:
  ```json
  {
    "time": "2026-12-31T15:54:39.275326334Z",
    "level": "WARN",
    "msg": "rate limiter fallback triggered",
    "trace_id": "4c23122de2c95f5911074c69e11a8fbd",
    "span_id": "acc7cd7a30038c8a",
    "key": "chaos:standard:7-757",
    "criticality": "standard",
    "allowed": true,
    "tier": "fallback",
    "reason": "FAIL_OPEN_DEGRADED: CIRCUIT_BREAKER_OPEN",
    "breaker_state": "open"
  }
  ```
- **Traces (Tempo 2.9):** Verified **481 live `POST /v1/check` traces** ingested from `distributed-rate-limiter` via OTLP gRPC (`http://tempo.observability.svc.cluster.local:3200/api/search`).

---

## Memory Budget & Measured Footprint

| Component / Node | Configured Requests / Limits | Notes |
| --- | --- | --- |
| ArgoCD (`argocd`) | `controller: 256Mi/640Mi`, `repoServer: 128Mi/512Mi` | Tuned after initial `OOMKilled` rendering `kube-prometheus-stack` CRDs |
| Prometheus + Alertmanager + Operator | `~300Mi / 824Mi` | 24h retention, `15s` scrape interval |
| Grafana 13.4 | `160Mi / 384Mi` (`1000m` CPU limit) | `GF_PLUGINS_PREINSTALL_DISABLED=true` for ~30s cold boot |
| Loki 3.x (SingleBinary) | `128Mi / 320Mi` | 2 GiB `local-path` PVC for writable `/var/loki` |
| Tempo 2.9 (SingleBinary) | `128Mi / 320Mi` | Local WAL/blocks, 24h retention |
| OpenTelemetry Collector (DaemonSet x3) | `64Mi / 256Mi` per node (`500m` CPU limit) | `filelog` -> Loki + OTLP gRPC -> Tempo |
| Redis 7.4 + `redis_exporter` | `80Mi / 256Mi` | Password-authenticated, `maxmemory 128mb`, LRU |
| `distributed-rate-limiter` (2–6 HPA pods) | `32Mi / 128Mi` per pod | `readOnlyRootFilesystem`, non-root `65532`, `drop: ALL` |

**Measured `docker stats` across all 3 `k3d` nodes:** **3.74–3.98 GiB / 5.76 GiB** (`server-0`: ~1.99 GiB, `agent-1`: ~1.23 GiB, `agent-0`: ~760 MiB, `serverlb`: 4.5 MiB, `tools`: 1.1 MiB).

---

## Design Trade-offs, Failure Modes & ADRs

Architecture Decision Records live in [`docs/adr/`](docs/adr/):
- [ADR-0001: Choose `k3d` Over `kind` for the Local Multi-Node Platform](docs/adr/0001-k3d-over-kind-for-local-platform.md)
- [ADR-0002: ArgoCD App-of-Apps Pattern with Explicit Sync Waves](docs/adr/0002-argocd-app-of-apps-with-sync-waves.md)
- [ADR-0003: Single-Binary LGTM Stack Within a 3.5 GiB Peak RAM Budget](docs/adr/0003-single-binary-lgtm-memory-budget.md)
- [ADR-0004: Modular Terraform with Optional On-Demand LocalStack](docs/adr/0004-optional-localstack-for-iac-validation.md)

### Observed Failure Modes & Engineering Lessons
| Finding | Root Cause | Mitigation / Lesson |
| --- | --- | --- |
| **0.18% transient `502`/`503` during `pod-kill.ps1`** | `distroless/static-debian12:nonroot` has no shell/`sleep` binary for a Kubernetes `preStop` hook, so Traefik briefly forwards requests to a terminating pod during endpoint propagation (~100 ms). | Keep distroless for minimal attack surface; mitigate with an in-process readiness drain delay in Go before `httpServer.Shutdown`. |
| **`RedisDown` did not fire when scaling `redis` to `0`** | With `redis_exporter` running as a sidecar, scaling the Deployment to `0` removes the scrape target so `redis_up` becomes **absent** rather than `0`. | Hardened `RedisDown` PromQL expression in `charts/rate-limiter/templates/prometheusrule.yaml` to `absent(redis_up) or redis_up == 0`. |
| **Grafana 13.x startup timeouts on Hyper-V** | Background plugin preinstall downloads + slow SQLite `fsync` on Hyper-V exceeded the default 60s `livenessProbe` delay. | Set `GF_PLUGINS_PREINSTALL_DISABLED=true`, `deploymentStrategy: Recreate`, `cpu: 1000m`, and `initialDelaySeconds: 240`, reducing cold start to ~30s. |
| **Tempo `emptyDir` resets traces on restart** | Local single-binary Tempo uses ephemeral container storage to stay lightweight on a 6 GB Docker VM. | Production deployments back Loki and Tempo with KMS-encrypted S3 buckets modeled in `infra/terraform/modules/observability-storage`. |
| **ArgoCD CRD sync OOMs at `350Mi`** | Rendering `kube-prometheus-stack` 96.x CRDs briefly spiked controller and repo-server RSS above initial tight limits. | Bumped `controller` to `640Mi` and `repoServer` to `512Mi` with zero subsequent OOMs. |

---

## Infrastructure as Code (Terraform + Optional LocalStack)

Under [`infra/terraform/`](infra/terraform/):
- **`modules/observability-storage/`** — KMS-encrypted S3 buckets for Loki chunks & Tempo traces with key rotation, explicit KMS root key policy, public access block, versioning, ownership enforcement, and lifecycle expiration rules.
- **`modules/secrets/`** — AWS Secrets Manager entries for Redis and Grafana credentials encrypted with the managed KMS key.
- **`environments/aws-prod/`** — Production reference blueprint validated offline in CI (`terraform fmt`, `terraform validate`, `tflint`, `Trivy`, `Checkov 3.x`).
- **`environments/localstack/`** — Optional standalone LocalStack 4.0 profile (`.\scripts\localstack-up.ps1` / `-Destroy`). Run it **after** `.\scripts\down.ps1` on 6 GB Docker VMs so LocalStack does not compete with `k3d` for Hyper-V memory.

---

## DevSecOps CI Pipeline (GitHub Actions, $0)

Every push and PR to `main` executes 4 automated jobs in [`.github/workflows/ci.yml`](.github/workflows/ci.yml):
1. **`lint-and-validate`** — `yamllint`, `helm lint`, `helm template` (`values-local.yaml` & `values-prod.yaml`), and strict `kubeconform` validation across Helm and Kustomize bundles.
2. **`security-scan`** — **Trivy** misconfiguration scan (`CRITICAL`/`HIGH`, 0 findings) + **Checkov 3.x** Terraform policy compliance with explicit documented skips in `.checkov.yaml` and inline KMS comments.
3. **`terraform-validate`** — `terraform fmt -check -recursive`, `terraform validate` across both `aws-prod` and `localstack`, and `tflint --recursive`.
4. **`k3d-smoke-test`** — Spins up an ephemeral `k3d` cluster on `ubuntu-latest`, deploys `platform/namespaces`, Redis, and `charts/rate-limiter` using the public GHCR image, and asserts `/healthz` (`200 OK`), `/metrics` (`ratelimit_requests_total`), and `POST /v1/check` (`200 -> 200 -> 429`).

---

## Repository Structure

```text
ratelimit-platform-gitops/
├── .github/workflows/ci.yml     # 4-job DevSecOps CI pipeline
├── charts/rate-limiter/         # Hardened Helm chart (HPA, PDB, NetPol, SM, PR)
├── cluster/k3d-config.yaml      # Multi-node k3d cluster topology (1s + 2a)
├── docs/
│   ├── adr/                     # 4 Architecture Decision Records
│   └── assets/                  # Real ArgoCD & Grafana screenshots
├── gitops/
│   ├── bootstrap/               # ArgoCD AppProject & root App-of-Apps
│   └── apps/                    # Sync-wave Applications (0, 1, 2)
├── infra/terraform/             # Reusable AWS modules + aws-prod + localstack
├── platform/
│   ├── argocd/                  # Tuned ArgoCD Helm values
│   ├── namespaces/              # Namespaces, PSS, ResourceQuotas, LimitRanges
│   ├── observability/           # LGTM values, OTel Collector & dashboard JSONs
│   └── redis/                   # Non-root Redis 7.4 + exporter Kustomize bundle
├── scripts/                     # up.ps1, down.ps1, smoke-test.ps1, localstack-up.ps1
├── tests/
│   ├── k6/                      # baseline.js, hpa-stress.js, chaos-redis.js
│   └── chaos/                   # redis-outage.ps1, pod-kill.ps1
├── .checkov.yaml
├── .yamllint.yaml
├── LICENSE                      # MIT — Copyright (c) 2026 Rodrigo Agreda
└── Makefile
```

---

## License

MIT License — Copyright (c) 2026 Rodrigo Agreda. See [LICENSE](LICENSE).
