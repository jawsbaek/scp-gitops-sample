# 리뷰 #5: CI/CD 및 자동화 개선사항

> **범위**: `.github/workflows/`, `Makefile`, `.githooks/`, `.tflint.hcl`
> **발견일**: 2026-03-04
> **심각도 분포**: CRITICAL 2건 / HIGH 2건 / MEDIUM 3건

---

## 학습 포인트

CI/CD 파이프라인 구조를 먼저 파악합니다.

```
.github/workflows/
├── terraform-validate.yaml   # PR 시 Terraform 검증 (fmt, validate, plan)
├── policy-check.yaml         # PR 시 정책 검증 (OPA, Kyverno, Conftest)
└── gitops-sync.yaml          # 태그 push 시 Argo CD 동기화

Makefile                      # 로컬 개발 + CI 공통 명령어
.githooks/pre-commit          # 커밋 전 tofu fmt 자동 실행
.tflint.hcl                   # TFLint 설정
```

### 트리거 흐름

```
feature/* 브랜치 → PR → main
  ├── terraform-validate.yaml 실행 (Terraform 검증)
  └── policy-check.yaml 실행 (정책 검증)

main 브랜치 → 태그(v*.*.*) push
  └── gitops-sync.yaml 실행
      ├── v1.0.0-rc.1 → staging 환경 배포
      └── v1.0.0      → prod 환경 배포
```

---

## CRITICAL-01: OPA 테스트가 0건으로 성공 처리됨

**파일**: `.github/workflows/policy-check.yaml` (OPA 테스트 단계)

### 현재 동작

```yaml
- name: OPA 정책 단위 테스트
  run: |
    opa test policies/opa/ \
      --verbose \
      --coverage \
      --format pretty
  continue-on-error: true   # ← 실패해도 계속 진행
```

### 문제점

1. `policies/opa/` 디렉토리에 `*_test.rego` 파일이 **없음**
2. `opa test`는 테스트 파일이 없으면 **0건 성공(exit 0)**을 반환
3. `continue-on-error: true`이므로 실패해도 CI가 통과

결과: **정책 검증 CI가 존재하지만 아무것도 검증하지 않습니다**.

### 학습: CI에서 "빈 성공" 방지

```yaml
# 테스트 파일 존재 여부 먼저 확인
- name: OPA 테스트 파일 존재 확인
  run: |
    TEST_COUNT=$(find policies/opa/ -name "*_test.rego" | wc -l)
    if [ "$TEST_COUNT" -eq 0 ]; then
      echo "ERROR: OPA 테스트 파일이 없습니다!"
      exit 1
    fi

- name: OPA 정책 단위 테스트
  run: |
    opa test policies/opa/ --verbose --coverage
  # continue-on-error 제거 → 실패 시 CI 차단
```

---

## CRITICAL-02: Conftest 정책 디렉토리가 존재하지 않음

**파일**: `.github/workflows/policy-check.yaml` + `Makefile:240-248`

### CI 코드

```yaml
conftest test /tmp/tfplan.json \
  --policy policies/conftest/ \
  ...
```

### Makefile 코드

```makefile
conftest-check: check-env
  cd $(TF_DIR) && $(TF) show -json $(ENV).tfplan | \
  $(CONFTEST) test - -p $(CURDIR)/$(POLICIES_DIR)/conftest/;
```

### 현재 디렉토리 구조

```
policies/
├── opa/        ← 존재
├── kyverno/    ← 존재
└── conftest/   ← 존재하지 않음!
```

### 문제점

`policies/conftest/` 디렉토리가 없으므로:
- CI의 Conftest 단계가 "정책 없음" 에러로 실패 또는 무시
- Makefile의 `conftest-check` 타겟이 항상 실패

### 학습: OPA vs Conftest 차이

| | OPA (Gatekeeper) | Conftest |
|---|---|---|
| **대상** | Kubernetes 런타임 | Terraform plan JSON, YAML 파일 등 |
| **실행 시점** | Pod 생성 시 (Admission Webhook) | CI 파이프라인에서 (pre-deploy) |
| **정책 언어** | Rego | Rego (동일) |

현재 OPA 정책(`policies/opa/`)은 Kubernetes 입력을 기대하므로, Terraform plan JSON용 정책은 **별도로 작성**해야 합니다.

### 수정 방향

```
policies/
├── opa/         # K8s 런타임 정책 (기존)
├── kyverno/     # K8s 런타임 정책 (기존)
└── conftest/    # Terraform plan 정책 (신규 필요)
    ├── main.rego        # 리전 검증, 태그 검증, 암호화 검증
    └── main_test.rego   # 테스트
```

Conftest 정책 예시:
```rego
package main

deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "samsungcloudplatformv2_vpc_vpc"
    not resource.change.after.tags["environment"]
    msg := sprintf("VPC '%s'에 environment 태그가 필수입니다.", [resource.address])
}
```

---

## HIGH-01: CI에서 자격 증명을 파일로 기록

**파일**: `.github/workflows/terraform-validate.yaml:150-160`

### 현재 코드

```yaml
- name: SCP 자격 증명 설정
  run: |
    cat > ~/.scpconf << EOF
    [default]
    auth_method = iam
    access_key = ${{ secrets[format('SCP_ACCESS_KEY_{0}', ...)] }}
    secret_key = ${{ secrets[format('SCP_SECRET_KEY_{0}', ...)] }}
    project_id = ${{ secrets.SCP_PROJECT_ID }}
    region = KR-1
    EOF
    chmod 600 ~/.scpconf
```

### 문제점

1. 자격 증명이 `~/.scpconf` **파일로 기록**됨
2. 이후 단계(step)에서 이 파일을 읽을 수 있음
3. 워크플로우 종료 후 **정리(cleanup)가 없음**
4. GitHub Actions 러너 캐시에 남을 수 있음

### 학습: CI에서 Secret 안전하게 사용하기

```yaml
# 더 안전한 방법: 환경변수로만 전달
- name: Terraform 초기화
  env:
    SCP_TF_ACCESS_KEY: ${{ secrets.SCP_ACCESS_KEY_DEV }}
    SCP_TF_SECRET_KEY: ${{ secrets.SCP_SECRET_KEY_DEV }}
  run: |
    cd environments/${{ matrix.environment }}
    terraform init -backend=false -input=false
```

파일이 필요한 경우 반드시 정리:
```yaml
- name: 자격 증명 정리
  if: always()
  run: rm -f ~/.scpconf
```

---

## HIGH-02: OpenTofu 레지스트리 화이트리스트가 너무 넓음

**파일**: `.github/workflows/terraform-validate.yaml:354-365`

### 현재 코드

```yaml
- name: OpenTofu 레지스트리 설정
  run: |
    cat > ~/.tofurc << 'EOF'
    provider_installation {
      direct {
        include = [
          "registry.terraform.io/*/*",     # 모든 Terraform 프로바이더
          "registry.opentofu.org/*/*"      # 모든 OpenTofu 프로바이더
        ]
      }
    }
    EOF
```

### 문제점

`/*/*`는 **모든 프로바이더**를 허용합니다. AWS, Azure, GCP 등 SCP 외부 프로바이더도 설치 가능합니다. CLAUDE.md: *"외부(비 SCP) 클라우드 프로바이더 리소스 생성 → 데이터 주권 정책 위반"*

### 수정 방법

```hcl
provider_installation {
  direct {
    include = [
      "registry.terraform.io/SamsungSDSCloud/*",
      "registry.terraform.io/hashicorp/null",
      "registry.terraform.io/hashicorp/local",
      "registry.opentofu.org/SamsungSDSCloud/*"
    ]
  }
}
```

---

## MEDIUM-01: Makefile의 `validate` 타겟이 init 없이 실행 시 실패

**파일**: `Makefile:162-171`

### 현재 코드

```makefile
validate: ## 모든 환경의 Terraform 코드 검증
    @for env in dev staging prod; do \
        cd environments/$$env && $(TF) validate && cd ../..; \
    done
```

### 문제점

`terraform validate`는 `terraform init` 이후에만 작동합니다. `.terraform` 디렉토리가 없으면:

```
Error: Could not load plugin
```

CI의 `ci-validate` 타겟도 동일한 문제:
```makefile
ci-validate: fmt-check validate lint   # init 의존성 없음
```

### 학습: Makefile 의존성 체인

```makefile
# 개선: validate가 init에 의존
validate: init ## 모든 환경의 Terraform 코드 검증
```

또는 validate 내부에서 init 상태를 확인:
```makefile
validate:
    @for env in dev staging prod; do \
        if [ ! -d "environments/$$env/.terraform" ]; then \
            echo "초기화 중: $$env"; \
            cd environments/$$env && $(TF) init -backend=false && cd ../..; \
        fi; \
        cd environments/$$env && $(TF) validate && cd ../..; \
    done
```

---

## MEDIUM-02: Makefile의 `destroy` 타겟에 prod 보호 없음

**파일**: `Makefile:139-146`

### 현재 코드

```makefile
destroy: check-env
    @echo "$(RED)[$(ENV)] 경고: 모든 리소스가 삭제됩니다!$(RESET)"
    @echo "$(RED)계속하시겠습니까? 'yes'를 입력하세요:$(RESET)"
    @read ans; [ "$$ans" = "yes" ] || { echo "취소됨"; exit 1; }
    cd $(TF_DIR) && $(TF) destroy -var-file="terraform.tfvars"
```

### 문제점

`make destroy ENV=prod`를 실행하면 "yes" 한 번만 입력하면 **프로덕션 인프라가 삭제**됩니다.

### 수정 방법

```makefile
destroy: check-env
    @if [ "$(ENV)" = "prod" ]; then \
        echo "$(RED)프로덕션 환경 삭제는 --force-destroy 플래그가 필요합니다.$(RESET)"; \
        echo "$(RED)사용법: make destroy ENV=prod FORCE=true$(RESET)"; \
        [ "$(FORCE)" = "true" ] || exit 1; \
    fi
    @echo "$(RED)[$(ENV)] 경고: 모든 리소스가 삭제됩니다!$(RESET)"
    @echo "$(RED)환경명 '$(ENV)'를 입력하세요:$(RESET)"
    @read ans; [ "$$ans" = "$(ENV)" ] || { echo "취소됨"; exit 1; }
```

---

## MEDIUM-03: TFLint 설정이 사실상 비활성화

**파일**: `.tflint.hcl`

### 현재 코드

```hcl
rule "terraform_unused_declarations" {
  enabled = false
}
```

### 문제점

유일한 규칙이 `enabled = false`입니다. TFLint가 **아무것도 검사하지 않습니다**. LB 모듈의 미사용 변수(`health_check_path`, `health_check_port`)도 감지되지 않았습니다.

### 학습: TFLint 권장 설정

```hcl
# .tflint.hcl

# 필수 규칙
rule "terraform_required_version" {
  enabled = true
}

rule "terraform_required_providers" {
  enabled = true
}

rule "terraform_standard_module_structure" {
  enabled = true
}

rule "terraform_naming_convention" {
  enabled = true
  format  = "snake_case"
}

# 미사용 선언 감지 (false positive가 있으면 개별 무시)
rule "terraform_unused_declarations" {
  enabled = true
}

# 타입 없는 변수 경고
rule "terraform_typed_variables" {
  enabled = true
}
```

---

## Pre-commit Hook 분석

**파일**: `.githooks/pre-commit`

### 현재 기능

```bash
# 스테이징된 .tf 파일에 tofu fmt 자동 실행
STAGED_TF=$(git diff --cached --name-only --diff-filter=ACM | grep '\.tf$' || true)
# ...
tofu fmt -no-color "$dir"
```

### 잘 된 점

- 변경된 디렉토리 단위로만 fmt 실행 (전체 스캔 방지)
- fmt 후 자동 재스테이징 (`git add`)
- tofu 미설치 시 조용히 건너뜀 (but 이것은 단점이기도 함)

### 개선 가능한 점

1. **tofu 미설치 시 경고**: 현재 `tofu fmt` 실패 시 조용히 넘어감
2. **Secret 스캔 부재**: `access_key`, `secret_key` 같은 하드코딩된 자격 증명을 감지하지 않음

```bash
# Secret 스캔 추가 예시
SECRETS_FOUND=$(git diff --cached --diff-filter=ACM | grep -iE '(access_key|secret_key|password)\s*=' || true)
if [[ -n "$SECRETS_FOUND" ]]; then
  echo "⚠ 자격 증명이 감지되었습니다!"
  echo "$SECRETS_FOUND"
  exit 1
fi
```

---

## CI/CD 보안 체크리스트

| 검사 항목 | 현재 상태 | 비고 |
|-----------|-----------|------|
| Terraform fmt 검사 | PASS | CI + pre-commit 모두 적용 |
| Terraform validate | PASS | CI에서 실행 (init -backend=false) |
| TFLint | **FAIL** | 규칙이 비활성화됨 |
| Checkov 보안 스캔 | PASS | CI에서 실행 |
| OPA 테스트 | **FAIL** | 테스트 파일 없음, 0건 성공 |
| Conftest | **FAIL** | 정책 디렉토리 없음 |
| Kyverno 검증 | PASS | CI에서 app-manifests에 적용 |
| Secret 스캔 | **FAIL** | pre-commit에 없음 |
| 자격 증명 파일 정리 | **FAIL** | CI에서 cleanup 없음 |

---

## 다음 단계

- [06-app-manifests.md](./06-app-manifests.md) — Kubernetes 애플리케이션 매니페스트
