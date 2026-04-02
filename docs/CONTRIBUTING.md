# 기여 가이드

> SCP GitOps Infrastructure 프로젝트에 기여하는 방법

---

## 목차

1. [빠른 시작 (5분 가이드)](#1-빠른-시작-5분-가이드)
2. [브랜치 전략 및 PR 프로세스](#2-브랜치-전략-및-pr-프로세스)
3. [Terraform 코드 컨벤션](#3-terraform-코드-컨벤션)
4. [YAML 작성 규칙](#4-yaml-작성-규칙)
5. [정책 변경 프로세스](#5-정책-변경-프로세스)
6. [커밋 메시지 규칙](#6-커밋-메시지-규칙)
7. [코드 리뷰 가이드라인](#7-코드-리뷰-가이드라인)
8. [릴리스 태그 및 배포 절차](#8-릴리스-태그-및-배포-절차)

---

## 1. 빠른 시작 (5분 가이드)

처음 기여하는 분을 위한 최소한의 환경 설정 절차입니다.

### 개발 환경 체크리스트

아래 항목을 순서대로 확인하세요.

```bash
# 1단계: 필수 도구 설치 여부 확인
/usr/bin/make check-tools
```

| 도구 | 필수 여부 | 설치 방법 |
|------|-----------|-----------|
| `tofu` (OpenTofu ≥ 1.8) | 필수 | https://opentofu.org/docs/intro/install/ |
| `kubectl` | 필수 | https://kubernetes.io/docs/tasks/tools/ |
| `opa` | 정책 작업 시 필수 | `brew install opa` |
| `conftest` | 정책 작업 시 필수 | `brew install conftest` |
| `kyverno` CLI | 정책 작업 시 필수 | `brew install kyverno` |
| `tflint` | 권장 | `brew install tflint` |
| `pre-commit` | 권장 | `pip install pre-commit` |

```bash
# 2단계: 저장소 클론
git clone https://github.com/your-org/scp-gitops-gemini.git
cd scp-gitops-gemini

# 3단계: pre-commit 훅 설치 (권장 — 커밋 전 자동 검증)
pre-commit install

# 4단계: 환경 변수 확인 (CI/CD 자격 증명)
# ~/.claude/settings.json 또는 셸 프로파일에 아래 변수가 설정되어 있어야 합니다.
echo "SCP_TF_ACCESS_KEY: ${SCP_TF_ACCESS_KEY:-(미설정)}"
echo "SCP_TF_SECRET_KEY: ${SCP_TF_SECRET_KEY:-(미설정)}"

# 5단계: dev 환경 초기화 및 검증
/usr/bin/make init ENV=dev
/usr/bin/make validate
```

> **주의**: zsh 환경에서는 `make` 대신 `/usr/bin/make`를 사용하세요.
> zsh autoload 충돌(`make: function definition file not found`)이 발생할 수 있습니다.

### pre-commit 훅 구성

`.pre-commit-config.yaml`:
```yaml
repos:
  - repo: https://github.com/antonbabenko/pre-commit-terraform
    rev: v1.90.0
    hooks:
      - id: terraform_fmt
      - id: terraform_validate
      - id: terraform_tflint
      - id: terraform_checkov
        args:
          - --args=--skip-check CKV_SCP_1
  - repo: https://github.com/pre-commit/pre-commit-hooks
    rev: v4.6.0
    hooks:
      - id: check-yaml
      - id: check-json
      - id: end-of-file-fixer
      - id: trailing-whitespace
      - id: detect-private-key
```

### 첫 번째 기여 — 추천 흐름

```
1. 이슈 확인 또는 생성
2. feature/* 브랜치 생성
3. 변경 작업
4. /usr/bin/make validate   # Terraform 문법 검증
5. /usr/bin/make opa-test   # 정책 테스트 (정책 변경 시)
6. PR 생성 → CI 통과 확인 → 리뷰 요청
```

---

## 2. 브랜치 전략 및 PR 프로세스

> 브랜칭 전략 및 PR 프로세스 상세: [BRANCHING.md](BRANCHING.md)를 참조하세요.

---

## 3. Terraform 코드 컨벤션

### 파일 구조

```
environments/dev/
├── main.tf          # 모듈 호출 및 로컬 리소스
├── variables.tf     # 변수 선언
├── outputs.tf       # 출력값 정의
├── versions.tf      # Provider 버전 제약
├── backend.tf       # 백엔드 설정
├── locals.tf        # 로컬 값 정의
├── data.tf          # 데이터 소스 (별도 파일로 분리)
└── terraform.tfvars # 환경별 변수값 (git 제외)
```

### 명명 규칙

```hcl
# 리소스 이름: snake_case
resource "scp_ske_cluster" "main" { }
resource "scp_vpc" "primary" { }

# 모듈 이름: snake_case, 설명적으로
module "ske_cluster" { }
module "shared_network" { }

# 변수 이름: snake_case
variable "cluster_name" { }
variable "node_count" { }

# 출력값 이름: snake_case
output "cluster_endpoint" { }
output "vpc_id" { }

# 로컬 값: snake_case
locals {
  common_tags = { }
  name_prefix = ""
}
```

### 태그 표준

```hcl
# 모든 리소스에 필수 태그 추가
locals {
  common_tags = {
    Environment  = var.environment         # dev, staging, prod
    Project      = var.project_name        # scp-gitops
    Owner        = var.owner               # 담당자 이메일
    CostCenter   = var.cost_center         # 비용 센터 코드
    ManagedBy    = "terraform"             # 고정값
    Repository   = "scp-gitops-gemini"    # 저장소 이름
    LastModified = timestamp()             # 자동 설정
  }
}

resource "scp_ske_cluster" "main" {
  # ...
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-ske-cluster"
    Role = "kubernetes-cluster"
  })
}
```

### 변수 정의 규칙

```hcl
# 변수는 반드시 description과 type 명시
variable "cluster_name" {
  description = "SKE 클러스터 이름. 영문 소문자, 숫자, 하이픈만 허용."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.cluster_name))
    error_message = "클러스터 이름은 영문 소문자, 숫자, 하이픈만 포함해야 합니다."
  }
}

variable "node_count" {
  description = "초기 노드 수. 최소 1, 최대 20."
  type        = number
  default     = 2

  validation {
    condition     = var.node_count >= 1 && var.node_count <= 20
    error_message = "노드 수는 1에서 20 사이여야 합니다."
  }
}
```

### 모듈 작성 규칙

```hcl
# modules/scp-ske/README.md 자동 생성 (terraform-docs 사용)
# terraform-docs markdown . > README.md

# 모듈은 반드시 다음 포함:
# - variables.tf: 입력 변수
# - outputs.tf: 출력값
# - versions.tf: required_providers
# - README.md: 사용법 문서 (terraform-docs로 생성)
```

---

## 4. YAML 작성 규칙

### Kubernetes 매니페스트 규칙

```yaml
# 필수 레이블
metadata:
  labels:
    app.kubernetes.io/name: <앱 이름>
    app.kubernetes.io/version: <버전>
    app.kubernetes.io/component: <컴포넌트>  # backend, frontend, database
    app.kubernetes.io/part-of: <프로젝트>
    app.kubernetes.io/managed-by: argocd    # 또는 helm, kustomize

# 필수 어노테이션
metadata:
  annotations:
    # Argo CD 동기화 설정
    argocd.argoproj.io/sync-wave: "0"
```

### Kustomization 작성 규칙

```yaml
# kustomization.yaml 필수 필드
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

# 명시적 리소스 나열 (glob 사용 금지)
resources:
  - deployment.yaml
  - service.yaml
  - hpa.yaml

# 공통 레이블 (base에서 정의)
commonLabels:
  app.kubernetes.io/part-of: my-app

# 이미지 태그는 overlays에서만 변경
# base에서는 :latest 사용 금지
```

---

## 5. 정책 변경 프로세스

정책 변경은 모든 환경에 즉각적인 영향을 미치므로 특별한 주의가 필요합니다.

### 정책 변경 절차

```
1. 이슈 생성
   → 변경 이유, 영향 범위, 적용 환경 명시

2. policy/ 브랜치 생성
   git checkout -b policy/SKP-XXX-update-policy

3. 정책 코드 작성
   → OPA:      policies/opa/
   → Kyverno:  policies/kyverno/
   → Conftest: policies/conftest/terraform.rego

4. 정책 테스트 작성 (필수!)
   → OPA:     policies/opa/*_test.rego
   → 테스트 없는 정책 변경은 PR 거부

5. 로컬 테스트
   /usr/bin/make opa-test
   /usr/bin/make kyverno-validate

6. PR 생성
   → 보안팀 리뷰어 지정 필수
   → 영향 받는 리소스 목록 첨부

7. 단계별 롤아웃
   dev → staging → prod (각 단계 24시간 간격)

8. 모니터링
   → 배포 후 24시간 OPA/Kyverno 위반 모니터링
```

---

### PR 템플릿: `policy/SKP-XXX-update-policy`

정책 변경 PR을 생성할 때 아래 내용을 본문에 포함하세요.

```markdown
## 정책 변경 요약

- **정책 종류**: [ ] OPA  [ ] Kyverno  [ ] Conftest
- **변경 파일**: `policies/opa/security.rego` 등 경로 명시
- **변경 이유**: (예: kr-east1 리전 추가 허용)
- **영향 범위**: (예: 모든 Terraform plan, dev/staging/prod 환경)
- **롤백 방법**: (예: 이전 커밋으로 revert 후 재배포)

## OPA 단위 테스트 현황

- [ ] 신규 정책에 대한 `*_test.rego` 파일 생성
- [ ] 양성(allow) 케이스 테스트 포함
- [ ] 음성(deny) 케이스 테스트 포함
- [ ] `make opa-test` 로컬 통과 확인

로컬 테스트 실행 결과 붙여넣기:

    opa test policies/opa/ -v --coverage

## Kyverno ClusterPolicy 변경 (해당 시)

- [ ] `policies/kyverno/*.yaml` 변경 내용 설명
- [ ] `action: enforce` vs `audit` 설정 근거 명시
- [ ] `make kyverno-validate` 로컬 통과 확인
- [ ] 기존 배포 중인 리소스 위반 여부 사전 검토

변경된 Kyverno 정책 영향을 받는 리소스 목록:
| 네임스페이스 | 리소스 종류 | 이름 | 예상 결과 |
|---|---|---|---|
|  |  |  |  |

## Conftest 규칙 변경 (해당 시)

- [ ] `policies/conftest/terraform.rego` 변경 내용 설명
- [ ] 신규 `deny` / `warn` 규칙의 패키지명: `package terraform`
- [ ] `make conftest-check ENV=dev` 로컬 통과 확인
- [ ] 기존 tfplan에 대한 역호환성 확인

## 보안팀 리뷰 요청 사유

(보안팀이 집중적으로 검토해야 할 사항을 간략히 기술)
```

---

### OPA 정책 단위 테스트 작성 가이드

#### 파일 위치 및 네이밍 규칙

```
policies/opa/
├── security.rego              # 정책 구현
├── security_test.rego         # 단위 테스트 (같은 디렉토리)
├── data-sovereignty.rego
├── data_sovereignty_test.rego
├── cost-control.rego
├── cost_control_test.rego
└── networking.rego
    networking_test.rego
```

#### 테스트 작성 예시

```rego
# policies/opa/security_test.rego
package scp.security

# 테스트: 허용 리전(kr-west1)은 위반 없음
test_allow_kr_west1 {
  not deny[_] with input as {
    "planned_values": {
      "root_module": {
        "resources": [{
          "type": "scp_ske_cluster",
          "address": "module.ske.scp_ske_cluster.main",
          "values": {
            "region": "kr-west1"
          }
        }]
      }
    }
  }
}

# 테스트: 비허용 리전은 위반 발생
test_deny_unauthorized_region {
  deny[msg] with input as {
    "planned_values": {
      "root_module": {
        "resources": [{
          "type": "scp_ske_cluster",
          "address": "module.ske.scp_ske_cluster.main",
          "values": {
            "region": "us-east-1"
          }
        }]
      }
    }
  }
  msg  # deny 메시지가 존재하면 테스트 통과
}

# 테스트: privileged 컨테이너 거부
test_deny_privileged_container {
  deny[_] with input as {
    "planned_values": {
      "root_module": {
        "resources": [{
          "type": "kubernetes_deployment",
          "values": {
            "spec": [{
              "template": [{
                "spec": [{
                  "container": [{
                    "security_context": [{
                      "privileged": true
                    }]
                  }]
                }]
              }]
            }]
          }
        }]
      }
    }
  }
}
```

#### 테스트 커버리지 기준

| 구분 | 최소 요구 |
|------|-----------|
| 각 `deny` 규칙 | 양성(통과) + 음성(거부) 케이스 각 1개 이상 |
| 전체 커버리지 | 80% 이상 (`opa test --coverage` 확인) |
| CI 통과 기준 | `make opa-test` 0 failures |

---

### Kyverno ClusterPolicy 변경 절차

#### 1. 정책 파일 수정

```yaml
# policies/kyverno/restrict-registries.yaml 예시
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: restrict-registries
  annotations:
    policies.kyverno.io/description: |
      registry.example.com 이외의 레지스트리 사용을 금지합니다.
spec:
  # audit: 위반 감지만, enforce: 위반 시 배포 거부
  validationFailureAction: audit   # 신규 정책은 audit으로 시작
  rules:
    - name: check-registry
      match:
        any:
          - resources:
              kinds: [Pod]
      validate:
        message: "이미지는 registry.example.com에서만 허용됩니다."
        pattern:
          spec:
            containers:
              - image: "registry.example.com/*"
```

#### 2. 로컬 검증

```bash
# 정책 문법 검증 + 매니페스트 적용 시뮬레이션
/usr/bin/make kyverno-validate

# 특정 리소스에 대한 직접 테스트
kyverno apply policies/kyverno/restrict-registries.yaml \
  --resource app-manifests/base/deployment.yaml \
  --detailed-results
```

#### 3. `audit` → `enforce` 전환 기준

| 단계 | 조건 |
|------|------|
| `audit` 배포 | 신규 정책 최초 적용 시 |
| `audit` 모니터링 | dev 환경 24시간 이상 위반 없음 |
| `enforce` 전환 PR | staging 적용 전, 보안팀 승인 필요 |
| `enforce` 전체 적용 | staging 24시간 이상 위반 없음 후 prod 적용 |

---

### Conftest 규칙 추가 절차

Conftest는 `tofu plan -out plan.tfplan` 결과를 JSON으로 변환하여 검사합니다.

#### 파일 위치

```
policies/conftest/
└── terraform.rego    # 단일 파일, package terraform
```

#### 규칙 추가 방법

```rego
# policies/conftest/terraform.rego
package terraform

# 기존 규칙 아래에 신규 규칙 추가

# 신규 규칙 예시: 특정 서버 타입만 허용
deny[msg] {
  resource := input.planned_values.root_module.resources[_]
  resource.type == "scp_server"
  server_type := resource.values.server_type
  not startswith(server_type, "s1v")
  msg := sprintf(
    "%s: 허용되지 않는 서버 타입 '%s'. s1v{cpu}m{mem} 형식만 허용합니다.",
    [resource.address, server_type]
  )
}
```

#### 로컬 테스트

```bash
# plan 파일 생성 후 conftest 실행
/usr/bin/make plan ENV=dev
/usr/bin/make conftest-check ENV=dev

# 또는 직접 실행
cd environments
tofu show -json dev.tfplan | \
  conftest test - \
    --policy ../policies/conftest/ \
    --namespace terraform \
    --no-color
```

---

## 6. 커밋 메시지 규칙

[Conventional Commits](https://www.conventionalcommits.org/) 형식을 따릅니다.

```
<타입>[범위(선택)]: <제목>

[본문(선택)]

[꼬리말(선택)]
```

### 예시

```
feat(ske): dev 환경 노드 풀 자동 확장 설정 추가

- 최소 노드: 2, 최대 노드: 10
- CPU 사용률 70% 이상 시 스케일 업
- SCP SKE Cluster Autoscaler 활성화

Closes #123

---

fix(network): staging VPC에서 프라이빗 서브넷 라우팅 오류 수정

NAT 게이트웨이 라우팅 테이블 설정이 잘못되어
프라이빗 서브넷에서 외부 통신이 안 되는 문제 수정.

Fixes #456

---

policy(opa): 허용 SCP 리전 목록 업데이트

kr-east1 (부산) 리전 추가.
재해 복구 요구사항 충족을 위해 이중화 리전 지원.

Related #789
```

---

## 7. 코드 리뷰 가이드라인

### PR 작성자 자체 점검

```
코드 품질:
  [ ] tofu fmt -recursive -check 통과 (make fmt-check)
  [ ] tofu validate 통과 (make validate)
  [ ] tflint 경고 없음 (make lint)
  [ ] 불필요한 주석 제거

보안:
  [ ] 시크릿/자격 증명 코드에 없음
  [ ] checkov/tfsec 심각(HIGH) 이슈 없음
  [ ] 공개 접근 리소스 의도적인지 확인

정책:
  [ ] 필수 태그 모두 포함 (environment, team, managed-by)
  [ ] OPA 정책 테스트 작성 및 통과 (정책 변경 시)
  [ ] conftest 통과 (make conftest-check ENV=dev)

문서:
  [ ] 변수에 description 추가
  [ ] 복잡한 로직에 주석 추가
  [ ] README 업데이트 필요 시 반영
```

---

### 리뷰어 체크리스트 — 인프라 관점

인프라(environments/, modules/) 변경 PR을 리뷰할 때 확인합니다.

```
리소스 설계:
  [ ] 변경 의도가 코드에 명확히 반영됨
  [ ] 엣지 케이스 처리 (빈 목록, null 값 등)
  [ ] 불필요한 리소스 생성 없음
  [ ] prevent_destroy = true 누락 여부 (prod critical 리소스)

네트워크:
  [ ] 허용 리전(kr-west1, kr-east1)만 사용
  [ ] 인바운드/아웃바운드 규칙 최소 권한 원칙 준수
  [ ] CIDR 범위 과도하게 넓지 않음 (0.0.0.0/0 지양)
  [ ] 프라이빗 서브넷 우선 배치

운영:
  [ ] 롤백 가능한 변경 (state에 영향 최소화)
  [ ] 모니터링/알림 설정 포함
  [ ] 장애 시나리오 고려 (AZ 이중화 등)
  [ ] 비용 증가 예상 시 코멘트에 명시
```

---

### 리뷰어 체크리스트 — 정책 관점

정책(policies/) 변경 PR을 리뷰할 때 확인합니다.

```
OPA:
  [ ] 패키지명이 파일 경로와 일치 (package scp.security 등)
  [ ] deny 규칙의 에러 메시지가 명확하고 조치 방법 포함
  [ ] _test.rego에 양성/음성 케이스 모두 존재
  [ ] 커버리지 80% 이상 확인

Kyverno:
  [ ] ClusterPolicy spec.validationFailureAction 값 적절 (audit/enforce)
  [ ] 신규 정책은 audit로 시작하는지 확인
  [ ] match 조건이 의도한 리소스만 대상으로 하는지 확인
  [ ] 예외(exclude) 처리가 과도하게 넓지 않음

Conftest:
  [ ] package terraform 네임스페이스 사용
  [ ] deny/warn 구분 적절 (보안 위반: deny, 권고: warn)
  [ ] 에러 메시지에 리소스 주소(address) 포함
```

---

### 리뷰어 체크리스트 — 보안 관점

모든 PR 유형에 공통 적용합니다.

```
SCP 특화 검토:
  [ ] samsungcloudplatformv2 Provider 사용 여부
  [ ] 자격 증명 하드코딩 없음 (access_key, secret_key, password 등)
  [ ] 허용 리전(kr-west1, kr-east1)만 사용
  [ ] 컨테이너 이미지 출처: registry.example.com만 사용
  [ ] latest 태그 사용 없음

Kubernetes 보안:
  [ ] Pod SecurityContext 설정 완료
      - runAsNonRoot: true
      - readOnlyRootFilesystem: true
      - allowPrivilegeEscalation: false
  [ ] privileged: true 컨테이너 없음
  [ ] NetworkPolicy 적용 여부

Terraform 상태 보안:
  [ ] backend.tf encrypt = true 설정
  [ ] sse_algorithm = "AES256" 설정
  [ ] 상태 파일에 민감 정보 노출 없음 (sensitive = true 활용)
```

---

### 리뷰 응답 기준

| 상황 | 권장 응답 |
|------|-----------|
| 보안 정책 위반 | `Request changes` — 머지 차단 |
| 코드 품질 개선 필요 | `Request changes` — 수정 후 재요청 |
| 선택적 개선 제안 | `Comment` — 현재 PR 머지 가능 |
| 검토 완료 | `Approve` |

---

## 8. 릴리스 태그 및 배포 절차

### 태그 규칙

| 태그 형식 | 배포 대상 | 예시 |
|-----------|-----------|------|
| `v*.*.*-rc.*` | staging 환경 자동 배포 | `v1.2.0-rc.1` |
| `v*.*.*` | prod 환경 (수동 승인) | `v1.2.0` |

### Staging 릴리스 (`v*.*.*-rc.*`)

```bash
# 1. main 브랜치 최신 상태 확인
git checkout main && git pull origin main

# 2. RC 태그 생성 및 푸시
git tag -a v1.2.0-rc.1 -m "release candidate: v1.2.0-rc.1

변경 사항:
- feat(ske): 노드 풀 자동 확장 설정 추가
- fix(network): staging VPC 라우팅 오류 수정"

git push origin v1.2.0-rc.1

# 3. CI 파이프라인 확인 (GitHub Actions)
# → terraform-validate.yaml 통과 확인
# → policy-check.yaml 통과 확인

# 4. staging Argo CD 동기화 확인 (자동 동기화)
# kubectl context를 staging 클러스터로 전환 후:
/usr/bin/make argocd-status ENV=staging
```

### Production 릴리스 (`v*.*.*`)

```bash
# 1. RC 태그에서 staging 24시간 이상 안정 확인 후 진행

# 2. prod 릴리스 태그 생성
git tag -a v1.2.0 -m "release: v1.2.0

변경 사항:
- feat(ske): 노드 풀 자동 확장 설정 추가 (#101)
- fix(network): staging VPC 라우팅 오류 수정 (#102)

RC 태그: v1.2.0-rc.1
Staging 검증 기간: 2026-03-01 ~ 2026-03-02"

git push origin v1.2.0

# 3. prod Argo CD 수동 승인
# → prod 환경은 자동 동기화 비활성화 상태
# kubectl context를 prod 클러스터로 전환 후:
/usr/bin/make argocd-sync ENV=prod
```

### 핫픽스 절차

긴급 보안 패치 또는 서비스 장애 복구 시에만 적용합니다.

```bash
# 1. 핫픽스 브랜치 생성 (현재 prod 태그 기준)
git checkout v1.2.0
git checkout -b hotfix/CVE-2026-XXXX

# 2. 최소한의 수정만 적용
# → 수정 범위를 해당 이슈로 제한

# 3. 로컬 검증
/usr/bin/make validate
/usr/bin/make opa-test          # 정책 변경 시
/usr/bin/make security-scan     # 보안 관련 수정 시

# 4. PR 생성 → 긴급 리뷰 (보안팀 1인 이상 승인 필수)
# PR 제목 예시: "hotfix: CVE-2026-XXXX 취약점 패치"

# 5. main 머지 후 즉시 태그
git checkout main && git pull origin main
git tag -a v1.2.1 -m "hotfix: v1.2.1 — CVE-2026-XXXX 패치"
git push origin v1.2.1

# 6. staging 확인 없이 prod 즉시 배포 (긴급 시)
# → 배포 후 30분 이내 모니터링 의무화
/usr/bin/make argocd-sync ENV=prod
```

### 태그 삭제 (잘못 생성 시)

```bash
# 로컬 태그 삭제
git tag -d v1.2.0-rc.1

# 원격 태그 삭제 (주의: 이미 배포된 태그는 삭제 금지)
git push origin --delete v1.2.0-rc.1
```

### 릴리스 이후 확인 사항

```
배포 후 체크리스트:
  [ ] Argo CD 앱 상태 Healthy 확인 (/usr/bin/make argocd-status ENV=prod)
  [ ] 드리프트 없음 확인 (/usr/bin/make drift-detect ENV=prod)
  [ ] 주요 서비스 헬스체크 (/usr/bin/make stack-health ENV=prod)
  [ ] 모니터링 대시보드 이상 없음 (SigNoz)
  [ ] 배포 후 24시간 알림 채널 모니터링
```
