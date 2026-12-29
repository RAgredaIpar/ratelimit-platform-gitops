.PHONY: up down smoke load-baseline load-hpa chaos-redis chaos-pod lint tf-validate localstack-up localstack-down

PWSH := powershell -NoProfile -ExecutionPolicy Bypass -File

up:
	$(PWSH) scripts/up.ps1

down:
	$(PWSH) scripts/down.ps1

smoke:
	$(PWSH) scripts/smoke-test.ps1

load-baseline:
	docker run --rm -v "$(CURDIR)/tests/k6:/scripts" grafana/k6:latest run /scripts/baseline.js

load-hpa:
	docker run --rm -v "$(CURDIR)/tests/k6:/scripts" grafana/k6:latest run /scripts/hpa-stress.js

chaos-redis:
	$(PWSH) tests/chaos/redis-outage.ps1

chaos-pod:
	$(PWSH) tests/chaos/pod-kill.ps1

lint:
	helm lint charts/rate-limiter
	helm template rate-limiter charts/rate-limiter -f charts/rate-limiter/values-local.yaml > NUL
	helm template rate-limiter charts/rate-limiter -f charts/rate-limiter/values-prod.yaml > NUL
	trivy config --severity CRITICAL,HIGH charts/ platform/ gitops/ infra/terraform/

tf-validate:
	terraform fmt -check -recursive infra/terraform
	terraform -chdir=infra/terraform/environments/aws-prod init -backend=false
	terraform -chdir=infra/terraform/environments/aws-prod validate
	terraform -chdir=infra/terraform/environments/localstack init -backend=false
	terraform -chdir=infra/terraform/environments/localstack validate

localstack-up:
	$(PWSH) scripts/localstack-up.ps1

localstack-down:
	$(PWSH) scripts/localstack-up.ps1 -Destroy
