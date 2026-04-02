# =============================================================================
# SCP GitOps Infrastructure - Makefile
# =============================================================================
# 사용법: make <target> [ENV=dev|staging|prod]
# 예시:   make init ENV=dev
#         make plan ENV=staging
#         make apply ENV=prod
# =============================================================================

SHELL := /bin/bash
.DEFAULT_GOAL := help

# 색상 정의
RED    := $(shell printf '\033[0;31m')
GREEN  := $(shell printf '\033[0;32m')
YELLOW := $(shell printf '\033[0;33m')
BLUE   := $(shell printf '\033[0;34m')
RESET  := $(shell printf '\033[0m')

# 환경 변수
ENV          ?= dev
TF_DIR       := environments
MODULES_DIR  := modules
POLICIES_DIR := policies
ARGOCD_NS    := argocd
ARGOCD_APP   := root-app

# OpenTofu 바이너리 기본값 (Terraform 사용 시: make plan TF=terraform ENV=dev)
TF ?= tofu
TFLINT := tflint
OPA := opa
CONFTEST := conftest
ARGOCD := argocd

# SCP 자격 증명 → S3 백엔드 환경변수 매핑
# SCP_TF_ACCESS_KEY / SCP_TF_SECRET_KEY 하나로 Provider + Object Storage 백엔드 모두 인증합니다.
TF_BACKEND_ENV := AWS_ACCESS_KEY_ID=$(SCP_TF_ACCESS_KEY) AWS_SECRET_ACCESS_KEY=$(SCP_TF_SECRET_KEY)

# 공통 tofu 실행 접두사 (cd + 자격증명 주입)
TF_RUN = cd $(TF_DIR) && $(TF_BACKEND_ENV) $(TF)

# =============================================================================
# Help
# =============================================================================

.PHONY: help
help: ## 사용 가능한 명령어 목록 표시
	@echo ""
	@echo "$(BLUE)SCP GitOps Infrastructure - Makefile$(RESET)"
	@echo "======================================"
	@echo ""
	@echo "$(YELLOW)사용법:$(RESET) make <target> [ENV=dev|staging|prod]"
	@echo ""
	@echo "$(GREEN)Terraform 명령어:$(RESET)"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		grep -E '(init|plan|apply|destroy|validate|fmt|lint|output)' | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  $(BLUE)%-20s$(RESET) %s\n", $$1, $$2}'
	@echo ""
	@echo "$(GREEN)정책 및 보안:$(RESET)"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		grep -E '(policy|security|checkov|tfsec|opa|conftest)' | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  $(BLUE)%-20s$(RESET) %s\n", $$1, $$2}'
	@echo ""
	@echo "$(GREEN)GitOps 명령어:$(RESET)"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		grep -E '(argocd|sync|drift)' | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  $(BLUE)%-20s$(RESET) %s\n", $$1, $$2}'
	@echo ""
	@echo "$(GREEN)유틸리티:$(RESET)"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		grep -E '(clean|docs|check)' | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  $(BLUE)%-20s$(RESET) %s\n", $$1, $$2}'
	@echo ""

# =============================================================================
# 사전 조건 검사
# =============================================================================

.PHONY: check-env
check-env:
	@if [ -z "$(ENV)" ]; then \
		echo "$(RED)오류: ENV 변수가 설정되지 않았습니다. 예: make plan ENV=dev$(RESET)"; \
		exit 1; \
	fi
	@if [ ! -f "$(TF_DIR)/$(ENV).tfvars" ]; then \
		echo "$(RED)오류: 환경 설정 파일 '$(TF_DIR)/$(ENV).tfvars'가 존재하지 않습니다.$(RESET)"; \
		exit 1; \
	fi
	@echo "$(GREEN)환경: $(ENV)$(RESET)"

.PHONY: check-tools
check-tools: ## 필수 도구 설치 여부 확인
	@echo "$(BLUE)필수 도구 확인 중...$(RESET)"
	@command -v $(TF) >/dev/null 2>&1 || { echo "$(RED)$(TF) 바이너리가 설치되지 않았습니다. (OpenTofu: make ... TF=tofu)$(RESET)"; exit 1; }
	@echo "  ✓ $(TF): $$($(TF) version 2>/dev/null | head -1)"
	@command -v kubectl >/dev/null 2>&1 || echo "  $(YELLOW)⚠ kubectl이 설치되지 않았습니다.$(RESET)"
	@command -v $(ARGOCD) >/dev/null 2>&1 || echo "  $(YELLOW)⚠ argocd CLI가 설치되지 않았습니다.$(RESET)"
	@command -v $(TFLINT) >/dev/null 2>&1 || echo "  $(YELLOW)⚠ tflint이 설치되지 않았습니다.$(RESET)"
	@command -v $(OPA) >/dev/null 2>&1 || echo "  $(YELLOW)⚠ opa가 설치되지 않았습니다.$(RESET)"
	@command -v $(CONFTEST) >/dev/null 2>&1 || echo "  $(YELLOW)⚠ conftest가 설치되지 않았습니다.$(RESET)"
	@echo "$(GREEN)도구 확인 완료$(RESET)"

# =============================================================================
# Terraform 명령어
# =============================================================================

.PHONY: init
init: check-env ## Terraform 초기화 (ENV=dev|staging|prod)
	@echo "$(BLUE)[$(ENV)] Terraform 초기화 중...$(RESET)"
	$(TF_RUN) init \
		-backend-config="bucket=scp-gitops-tfstate-$(ENV)" \
		-backend-config="key=$(ENV)/terraform.tfstate" \
		-reconfigure
	@echo "$(GREEN)[$(ENV)] 초기화 완료$(RESET)"

.PHONY: init-upgrade
init-upgrade: check-env ## Terraform 초기화 (provider 업그레이드 포함)
	@echo "$(BLUE)[$(ENV)] Terraform 초기화 (업그레이드) 중...$(RESET)"
	$(TF_RUN) init -upgrade \
		-backend-config="bucket=scp-gitops-tfstate-$(ENV)" \
		-backend-config="key=$(ENV)/terraform.tfstate"
	@echo "$(GREEN)[$(ENV)] 업그레이드 초기화 완료$(RESET)"

.PHONY: plan
plan: check-env ## Terraform 플랜 실행 (ENV=dev|staging|prod)
	@echo "$(BLUE)[$(ENV)] Terraform 플랜 실행 중...$(RESET)"
	$(TF_RUN) plan \
		-var-file="$(ENV).tfvars" \
		-out="$(ENV).tfplan" \
		-parallelism=3 \
		-detailed-exitcode; code=$$?; [ $$code -eq 0 ] || [ $$code -eq 2 ] || exit $$code
	@echo "$(GREEN)[$(ENV)] 플랜 완료 - 결과: $(ENV).tfplan$(RESET)"

.PHONY: apply
apply: check-env ## Terraform 적용 (ENV=dev|staging|prod)
	@echo "$(YELLOW)[$(ENV)] Terraform 적용 시작 - 계속하시겠습니까? [y/N]$(RESET)"
	@read ans; [ "$$ans" = "y" ] || { echo "취소됨"; exit 1; }
	$(TF_RUN) apply "$(ENV).tfplan"
	@echo "$(GREEN)[$(ENV)] 적용 완료$(RESET)"

.PHONY: apply-auto
apply-auto: check-env ## Terraform 자동 적용 (CI/CD 전용)
	@echo "$(BLUE)[$(ENV)] Terraform 자동 적용 중...$(RESET)"
	$(TF_RUN) apply \
		-var-file="$(ENV).tfvars" \
		-parallelism=3 \
		-auto-approve
	@echo "$(GREEN)[$(ENV)] 자동 적용 완료$(RESET)"

.PHONY: destroy
destroy: check-env ## Terraform 리소스 삭제 (주의!)
	@echo "$(RED)[$(ENV)] 경고: 모든 리소스가 삭제됩니다!$(RESET)"
	@echo "$(RED)계속하시겠습니까? 'yes'를 입력하세요:$(RESET)"
	@read ans; [ "$$ans" = "yes" ] || { echo "취소됨"; exit 1; }
	$(TF_RUN) destroy \
		-var-file="$(ENV).tfvars" \
		-parallelism=3
	@echo "$(YELLOW)[$(ENV)] 삭제 완료$(RESET)"

.PHONY: output
output: check-env ## Terraform 출력값 표시 (ENV=dev|staging|prod)
	@echo "$(BLUE)[$(ENV)] Terraform 출력값:$(RESET)"
	$(TF_RUN) output -json

.PHONY: state-list
state-list: check-env ## Terraform 상태 파일의 리소스 목록 표시
	@echo "$(BLUE)[$(ENV)] Terraform 상태 리소스 목록:$(RESET)"
	$(TF_RUN) state list

# =============================================================================
# 코드 품질
# =============================================================================

.PHONY: validate
validate: ## Terraform 코드 검증
	@echo "$(BLUE)Terraform 코드 검증 중...$(RESET)"
	cd $(TF_DIR) && $(TF) validate
	@echo "$(GREEN)검증 완료$(RESET)"

.PHONY: fmt
fmt: ## Terraform 코드 포맷팅 (recursive)
	@echo "$(BLUE)Terraform 코드 포맷팅 중...$(RESET)"
	$(TF) fmt -recursive
	@echo "$(GREEN)포맷팅 완료$(RESET)"

.PHONY: fmt-check
fmt-check: ## Terraform 포맷 검사 (변경 없음)
	@echo "$(BLUE)Terraform 포맷 검사 중...$(RESET)"
	$(TF) fmt -recursive -check -diff
	@echo "$(GREEN)포맷 검사 완료$(RESET)"

.PHONY: lint
lint: ## tflint으로 모든 모듈 린트 검사
	@echo "$(BLUE)TFLint 실행 중...$(RESET)"
	@for dir in $(MODULES_DIR)/*/; do \
		echo "  린트 중: $$dir"; \
		cd $$dir && $(TFLINT) --init && $(TFLINT) && cd $(CURDIR); \
	done
	@echo "$(GREEN)린트 검사 완료$(RESET)"

# =============================================================================
# 보안 스캔
# =============================================================================

.PHONY: security-scan
security-scan: checkov tfsec ## 전체 보안 스캔 실행 (checkov + tfsec)

.PHONY: checkov
checkov: ## Checkov으로 보안 및 규정 준수 스캔
	@echo "$(BLUE)Checkov 보안 스캔 중...$(RESET)"
	checkov -d . \
		--skip-path ".terraform" \
		--skip-path "node_modules" \
		--framework terraform \
		--output cli \
		--output junitxml \
		--output-file-path checkov-report
	@echo "$(GREEN)Checkov 스캔 완료 - 결과: checkov-report$(RESET)"

.PHONY: tfsec
tfsec: ## tfsec으로 보안 스캔
	@echo "$(BLUE)tfsec 보안 스캔 중...$(RESET)"
	tfsec . \
		--format default \
		--format junit \
		--out tfsec-report.xml
	@echo "$(GREEN)tfsec 스캔 완료 - 결과: tfsec-report.xml$(RESET)"

# =============================================================================
# 정책 테스트
# =============================================================================

.PHONY: policy-test
policy-test: opa-test conftest-check ## 전체 정책 테스트 실행

.PHONY: opa-test
opa-test: ## OPA Rego 정책 테스트
	@echo "$(BLUE)OPA 정책 테스트 중...$(RESET)"
	@if [ -d "$(POLICIES_DIR)/opa" ]; then \
		$(OPA) test $(POLICIES_DIR)/opa/ -v --coverage; \
	else \
		echo "$(YELLOW)OPA 정책 디렉토리가 없습니다: $(POLICIES_DIR)/opa$(RESET)"; \
	fi
	@echo "$(GREEN)OPA 테스트 완료$(RESET)"

.PHONY: conftest-check
conftest-check: check-env ## Conftest로 Terraform plan 정책 체크
	@echo "$(BLUE)[$(ENV)] Conftest 정책 체크 중...$(RESET)"
	@if [ -f "$(TF_DIR)/$(ENV).tfplan" ]; then \
		cd $(TF_DIR) && $(TF) show -json $(ENV).tfplan | \
		$(CONFTEST) test - -p $(CURDIR)/$(POLICIES_DIR)/conftest/; \
	else \
		echo "$(YELLOW)플랜 파일이 없습니다. 먼저 'make plan ENV=$(ENV)'를 실행하세요.$(RESET)"; \
	fi
	@echo "$(GREEN)Conftest 체크 완료$(RESET)"

.PHONY: kyverno-validate
kyverno-validate: ## Kyverno 정책 검증
	@echo "$(BLUE)Kyverno 정책 검증 중...$(RESET)"
	@if command -v kyverno >/dev/null 2>&1; then \
		kyverno apply $(POLICIES_DIR)/kyverno/ \
			--resource app-manifests/base/; \
	else \
		echo "$(YELLOW)kyverno CLI가 설치되지 않았습니다.$(RESET)"; \
	fi
	@echo "$(GREEN)Kyverno 검증 완료$(RESET)"

# =============================================================================
# GitOps / Argo CD
# =============================================================================

.PHONY: argocd-login
argocd-login: check-env ## Argo CD 서버 로그인 (ENV 환경의 독립 인스턴스)
	@echo "$(BLUE)[$(ENV)] Argo CD 로그인 중...$(RESET)"
	@echo "  ※ 각 환경은 독립 Argo CD 인스턴스를 사용합니다. kubectl context가 [$(ENV)] 클러스터를 가리키는지 확인하세요."
	$(ARGOCD) login \
		$$(kubectl get svc argocd-server -n $(ARGOCD_NS) -o jsonpath='{.status.loadBalancer.ingress[0].ip}') \
		--username admin \
		--password $$(kubectl -n $(ARGOCD_NS) get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d) \
		--insecure
	@echo "$(GREEN)[$(ENV)] 로그인 완료$(RESET)"

.PHONY: argocd-sync
argocd-sync: check-env ## Argo CD 앱 동기화 (ENV 환경의 독립 인스턴스)
	@echo "$(BLUE)[$(ENV)] Argo CD 앱 동기화 중...$(RESET)"
	@echo "  ※ kubectl context가 [$(ENV)] 클러스터를 가리키는지 확인하세요."
	$(ARGOCD) app sync scp-$(ENV)-cluster-services --prune
	$(ARGOCD) app sync scp-$(ENV)-app-manifests --prune
	$(ARGOCD) app wait scp-$(ENV)-app-manifests --health --timeout 300
	@echo "$(GREEN)[$(ENV)] 동기화 완료$(RESET)"

.PHONY: argocd-status
argocd-status: check-env ## Argo CD 앱 상태 확인 (ENV 환경)
	@echo "$(BLUE)[$(ENV)] Argo CD 앱 상태:$(RESET)"
	$(ARGOCD) app list
	@echo ""
	$(ARGOCD) app get scp-$(ENV)-cluster-services
	$(ARGOCD) app get scp-$(ENV)-app-manifests

.PHONY: drift-detect
drift-detect: check-env ## 인프라 드리프트 감지
	@echo "$(BLUE)[$(ENV)] 드리프트 감지 중...$(RESET)"
	$(TF_RUN) plan \
		-var-file="$(ENV).tfvars" \
		-detailed-exitcode \
		-parallelism=3 \
		-refresh=true 2>&1 | tee /tmp/drift-$(ENV).log; \
	EXIT_CODE=$$?; \
	if [ $$EXIT_CODE -eq 0 ]; then \
		echo "$(GREEN)[$(ENV)] 드리프트 없음$(RESET)"; \
	elif [ $$EXIT_CODE -eq 2 ]; then \
		echo "$(YELLOW)[$(ENV)] 드리프트 감지됨! 상세 내용: /tmp/drift-$(ENV).log$(RESET)"; \
		exit 2; \
	else \
		echo "$(RED)[$(ENV)] 드리프트 감지 실패$(RESET)"; \
		exit 1; \
	fi

# =============================================================================
# 모든 환경 일괄 작업
# =============================================================================

.PHONY: plan-all
plan-all: ## 모든 환경 플랜 실행
	@echo "$(BLUE)모든 환경 플랜 실행 중...$(RESET)"
	@for env in dev staging prod; do \
		/usr/bin/make plan ENV=$$env; \
	done

# =============================================================================
# 정리
# =============================================================================

.PHONY: clean
clean: ## 생성된 파일 정리
	@echo "$(BLUE)생성된 파일 정리 중...$(RESET)"
	find . -name "*.tfplan" -delete
	find . -name "*.tfstate.*.backup" -delete
	find . -name "checkov-report*" -delete
	find . -name "tfsec-report*" -delete
	find . -name "conftest-report*" -delete
	@echo "$(GREEN)정리 완료$(RESET)"

.PHONY: clean-terraform
clean-terraform: ## .terraform 디렉토리 삭제 (재초기화 필요)
	@echo "$(YELLOW)경고: .terraform 디렉토리를 삭제합니다. 재초기화가 필요합니다.$(RESET)"
	find . -name ".terraform" -type d -exec rm -rf {} + 2>/dev/null || true
	find . -name ".terraform.lock.hcl" -delete 2>/dev/null || true
	@echo "$(GREEN)Terraform 캐시 삭제 완료$(RESET)"

# =============================================================================
# CI/CD 전용 타겟
# =============================================================================

.PHONY: ci-validate
ci-validate: fmt-check validate lint ## CI: 전체 검증 파이프라인

.PHONY: ci-security
ci-security: security-scan policy-test ## CI: 전체 보안 스캔

.PHONY: ci-plan
ci-plan: check-env ## CI: 플랜 (자동 승인 없음)
	@echo "$(BLUE)[$(ENV)] CI 플랜 실행 중...$(RESET)"
	$(TF_RUN) plan \
		-var-file="$(ENV).tfvars" \
		-out="$(ENV).tfplan"

.PHONY: ci-apply
ci-apply: check-env ## CI: 자동 적용 (CI/CD 파이프라인 전용)
	@echo "$(BLUE)[$(ENV)] CI 자동 적용 중...$(RESET)"
	$(TF_RUN) apply "$(ENV).tfplan"

# 변수 출력 (디버깅용)
.PHONY: debug-vars
debug-vars:
	@echo "ENV        = $(ENV)"
	@echo "TF_DIR     = $(TF_DIR)"
	@echo "MODULES    = $(MODULES_DIR)"
	@echo "POLICIES   = $(POLICIES_DIR)"

# =============================================================================
# Phase 1: 클러스터 부트스트랩
# =============================================================================

## bootstrap: SKE 클러스터 기본 환경 구성 (네임스페이스/StorageClass/CoreDNS)
.PHONY: bootstrap
bootstrap:
	@echo "=== 클러스터 부트스트랩 시작 (ENV=$(ENV)) ==="
	@chmod +x scripts/bootstrap.sh
	@ENV=$(ENV) scripts/bootstrap.sh

## ns-apply: 네임스페이스/ResourceQuota/LimitRange 적용
.PHONY: ns-apply
ns-apply:
	$(TF) -chdir=. version > /dev/null
	kubectl apply -k cluster-services/namespaces/overlays/$(ENV)

## storage-apply: StorageClass 및 VolumeSnapshotClass 적용
.PHONY: storage-apply
storage-apply:
	kubectl apply -k cluster-services/storage

## coredns-apply: CoreDNS 커스터마이징 적용
.PHONY: coredns-apply
coredns-apply:
	kubectl apply -k cluster-services/coredns

## health-check: 클러스터 전체 헬스체크
.PHONY: health-check
health-check:
	@echo "=== 클러스터 헬스체크 (ENV=$(ENV)) ==="
	@kubectl get nodes -o wide
	@kubectl get pods -A --field-selector=status.phase!=Running,status.phase!=Succeeded 2>/dev/null || true
	@kubectl get sc
	@kubectl get ns --show-labels

# =============================================================================
# Phase 2: 보안 기반 구축
# =============================================================================

## argocd-install: ArgoCD Helm 설치 (ENV=dev|staging|prod)
.PHONY: argocd-install
argocd-install:
	@echo "=== ArgoCD 설치 (ENV=$(ENV)) ==="
	@chmod +x scripts/install-argocd.sh
	@ENV=$(ENV) scripts/install-argocd.sh

## vault-init: OpenBao/Vault 초기화 및 K8s auth 설정
.PHONY: vault-init
vault-init:
	@echo "=== Vault 초기화 (ENV=$(ENV)) ==="
	@chmod +x scripts/init-vault.sh
	@ENV=$(ENV) scripts/init-vault.sh

## rbac-apply: RBAC 정책 적용
.PHONY: rbac-apply
rbac-apply:
	kubectl apply -k cluster-services/rbac

# ============================================================
# Phase 3: 정책 및 네트워크 강화
# ============================================================

## kyverno-apply: Kyverno 정책 전체 적용
.PHONY: kyverno-apply
kyverno-apply:
	kubectl apply -f policies/kyverno/

## netpol-apply: NetworkPolicy 적용
.PHONY: netpol-apply
netpol-apply:
	kubectl apply -k cluster-services/network-policies
	kubectl apply -k app-manifests/overlays/$(ENV)

## cert-manager-apply: cert-manager 인증서 리소스 적용
.PHONY: cert-manager-apply
cert-manager-apply:
	kubectl apply -k cluster-services/cert-manager

# ============================================================
# Phase 4: 운영 파이프라인 및 Day-2
# ============================================================

## backup-vault: Vault 스냅샷 백업
.PHONY: backup-vault
backup-vault:
	@echo "=== Vault 백업 (ENV=$(ENV)) ==="
	@chmod +x scripts/day2/backup-vault.sh
	@ENV=$(ENV) scripts/day2/backup-vault.sh

## rotate-secrets: Secret 강제 rotation
.PHONY: rotate-secrets
rotate-secrets:
	@echo "=== Secret rotation (ENV=$(ENV)) ==="
	@chmod +x scripts/day2/rotate-secrets.sh
	@ENV=$(ENV) scripts/day2/rotate-secrets.sh

# =============================================================================
# 스택 운영
# =============================================================================

.PHONY: bootstrap-openbao
bootstrap-openbao: ## OpenBao 초기화 및 정책 적용 (ENV=dev 필수)
	@./scripts/bootstrap-openbao.sh $(ENV)

.PHONY: cnpg-status
cnpg-status: ## CNPG 클러스터 상태 확인
	@./scripts/cnpg-init.sh

.PHONY: seed-dev-secrets
seed-dev-secrets: ## dev OpenBao 시크릿 초기 입력 (환경변수 사전 설정 필요)
	@./scripts/seed-secrets.sh

.PHONY: stack-health
stack-health: ## 전체 스택 헬스 체크 (ENV=dev)
	@./scripts/health-check.sh $(ENV)

.PHONY: app-sync
app-sync: ## ArgoCD 앱 동기화 트리거 (ENV 필수)
	$(ARGOCD) app sync -l app.kubernetes.io/part-of=scp-gitops --async

# =============================================================================
# 개발 환경 훅
# =============================================================================

.PHONY: hooks-install
hooks-install: ## pre-commit 훅 설치 (최초 1회 실행)
	@echo "$(BLUE)pre-commit 훅 설치 중...$(RESET)"
	@command -v pre-commit >/dev/null 2>&1 || { \
		echo "$(YELLOW)pre-commit이 없습니다. 설치 중: pip install pre-commit$(RESET)"; \
		pip install pre-commit; \
	}
	@chmod +x scripts/find-impact.sh scripts/pre-commit-impact.sh
	@pre-commit install
	@echo "$(GREEN)✓ pre-commit 훅 설치 완료$(RESET)"
	@echo "  이제 git commit 시 영향범위 경고가 자동으로 표시됩니다."

.PHONY: hooks-uninstall
hooks-uninstall: ## pre-commit 훅 제거
	@pre-commit uninstall
	@echo "$(GREEN)✓ pre-commit 훅 제거 완료$(RESET)"

.PHONY: review-impact
review-impact: ## 현재 변경사항의 영향범위 출력 (docs/README 갱신 권고)
	@echo "$(BLUE)변경 영향범위 분석 중...$(RESET)"
	@chmod +x scripts/find-impact.sh
	@CHANGED=$$(git diff --cached --name-only; git diff --name-only 2>/dev/null | sort -u); \
	if [ -z "$$CHANGED" ]; then \
		echo "$(YELLOW)변경된 파일이 없습니다.$(RESET)"; \
	else \
		echo "$$CHANGED" | xargs -I{} scripts/find-impact.sh "{}"; \
	fi
