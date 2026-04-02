# 정책 개발 가이드

> OPA Rego / Kyverno ClusterPolicy / Conftest 정책 작성 및 테스트 방법.
> SCP GitOps 프로젝트 정책 레이어 기여 시 참조하세요.

---

## 목차

1. [정책 아키텍처 개요](#1-정책-아키텍처-개요)
2. [OPA Rego 정책 작성](#2-opa-rego-정책-작성)
3. [Kyverno ClusterPolicy 작성](#3-kyverno-clusterpolicy-작성)
4. [Conftest Terraform Plan 정책 작성](#4-conftest-terraform-plan-정책-작성)
5. [정책 테스트 작성](#5-정책-테스트-작성)
6. [CI/CD 정책 검증 통합](#6-cicd-정책-검증-통합)
7. [정책 디버깅](#7-정책-디버깅)

---

## 1. 정책 아키텍처 개요

이 프로젝트의 정책은 두 레이어로 나뉩니다.

```
Layer 1: 사전 검증 (CI/CD)
  ├── OPA Rego (policies/opa/)
  │     └── 런타임 K8s Admission 정책 (단위 테스트 포함)
  └── Conftest (policies/conftest/)
        └── Terraform plan JSON 정책

Layer 2: 런타임 검증 (클러스터 내)
  └── Kyverno ClusterPolicy (policies/kyverno/)
        └── Kubernetes Admission Webhook
```

### 디렉토리 구조

```
policies/
├── opa/
│   ├── lib/                    # 공통 라이브러리 (허용 리전, 레지스트리 목록)
│   ├── security.rego           # 컨테이너 보안 정책
│   ├── security_test.rego      # 보안 정책 단위 테스트
│   ├── data-sovereignty.rego   # 데이터 주권 정책
│   ├── data_sovereignty_test.rego
│   ├── cost-control.rego       # 비용 제어 정책
│   ├── cost_control_test.rego
│   ├── networking.rego         # 네트워킹 정책
│   └── networking_test.rego
├── kyverno/
│   ├── restrict-registries.yaml
│   ├── require-labels.yaml
│   ├── resource-limits.yaml
│   └── ...
└── conftest/
    └── terraform.rego          # Terraform plan 검증
```

---

## 2. OPA Rego 정책 작성

### 기본 구조

```rego
# 역할을 첫 줄 주석으로 명시
# 런타임 K8s Admission 정책 — Kyverno 아닌 OPA Gatekeeper용
package scp.보안영역명

import future.keywords.in
import future.keywords.if
import future.keywords.contains

# ============================================================
# 정책 메타데이터
# ============================================================
# 정책명: scp-{영역}-policy
# 버전: v1.0.0
# 목적: ...

# ============================================================
# 위반 감지 규칙
# ============================================================

deny[msg] {
    # 1. 대상 리소스 종류 필터링
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet"}

    # 2. 예외 네임스페이스 제외
    namespace := get_namespace(input.review.object)
    not namespace in data.lib.scp.system_namespaces

    # 3. 조건 평가
    some container in get_all_containers(input.review.object)
    # ... 위반 조건 ...

    # 4. 오류 메시지 (규칙 코드 포함)
    msg := sprintf(
        "[SCP-{영역코드}-{번호}] 위반 내용: %v",
        [container.name]
    )
}
```

### SCP 특화 패턴

#### 공통 라이브러리 참조

허용 리전, 레지스트리 목록 등 공통 상수는 `data.lib.scp`에서 참조합니다.

```rego
# 허용 레지스트리 확인
is_approved_registry(image) if {
    some registry in data.lib.scp.allowed_registries
    startswith(image, registry)
}

# 허용 리전 확인
is_allowed_region(region) if {
    region in data.lib.scp.allowed_regions
    # 결과: {"kr-west1", "kr-east1"}
}
```

#### 시스템 네임스페이스 예외 처리

운영 정책은 시스템 네임스페이스에 적용하지 않습니다.

```rego
deny[msg] {
    namespace := get_namespace(input.review.object)

    # 시스템 네임스페이스는 정책 적용 제외
    not namespace in data.lib.scp.system_namespaces
    # system_namespaces: kube-system, argocd, cert-manager, openbao 등

    # ... 나머지 조건
}
```

#### 파드 스펙 추출 헬퍼

Pod, Deployment, StatefulSet 등 리소스 종류에 따라 spec 경로가 다릅니다.

```rego
# 파드 스펙 추출 — 리소스 종류별 경로 분기
get_pod_spec(obj) := obj.spec if {
    obj.kind == "Pod"
}
get_pod_spec(obj) := obj.spec.template.spec if {
    obj.kind in {"Deployment", "StatefulSet", "DaemonSet", "Job"}
}
get_pod_spec(obj) := obj.spec.jobTemplate.spec.template.spec if {
    obj.kind == "CronJob"
}

# 모든 컨테이너 추출 (init 컨테이너 포함)
get_all_containers(obj) := containers if {
    pod_spec := get_pod_spec(obj)
    init_containers := object.get(pod_spec, "initContainers", [])
    containers := array.concat(pod_spec.containers, init_containers)
}
```

#### 승인 어노테이션 패턴

예외적으로 허용이 필요한 경우 어노테이션으로 명시적 승인을 요구합니다.

```rego
deny[msg] {
    # ... 위반 조건 ...

    # 승인 어노테이션이 없는 경우만 차단
    not has_privileged_approval

    msg := "..."
}

has_privileged_approval if {
    input.review.object.metadata.annotations["scp.skcc.com/privileged-approved"] == "true"
    input.review.object.metadata.annotations["scp.skcc.com/security-review-completed"] == "true"
}
```

### 오류 코드 체계

새로운 정책 규칙에는 다음 코드 체계를 따릅니다.

| 접두사 | 영역 | 예시 |
|--------|------|------|
| `SCP-SEC-` | 컨테이너 보안 | `SCP-SEC-001` |
| `SCP-DS-` | 데이터 주권 | `SCP-DS-001` |
| `SCP-NET-` | 네트워킹 | `SCP-NET-001` |
| `SCP-COST-` | 비용 제어 | `SCP-COST-001` |
| `SCP-TF-` | Terraform plan | `SCP-TF-001` |
| `SCP-REG-` | 레지스트리 | `SCP-REG-001` |

---

## 3. Kyverno ClusterPolicy 작성

### 기본 구조

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: 정책-이름          # kebab-case
  annotations:
    # 필수 어노테이션
    policies.kyverno.io/title: "정책 제목"
    policies.kyverno.io/category: "카테고리"
    policies.kyverno.io/severity: high   # low / medium / high / critical
    policies.kyverno.io/subject: "Pod"
    policies.kyverno.io/description: >-
      정책 설명 (한국어)
    # SCP 커스텀 어노테이션
    scp.skcc.com/policy-version: "v1.0.0"
    scp.skcc.com/policy-owner: "platform-team"
    scp.skcc.com/compliance: "준수 기준"
spec:
  # enforce: 위반 시 거부 / audit: 위반 기록만
  validationFailureAction: enforce
  background: true  # 기존 리소스 감사 여부

  rules:
    - name: 규칙-이름    # kebab-case
      match:
        any:
          - resources:
              kinds:
                - Pod
      exclude:
        any:
          - resources:
              namespaces:
                - kube-system
                - argocd
                - cert-manager
                - openbao
      validate:
        message: "[SCP-REG-001] 위반 메시지"
        pattern:
          # 검증 패턴
```

### SCP 특화 패턴

#### 레지스트리 제한

```yaml
rules:
  - name: validate-registry
    match:
      any:
        - resources:
            kinds: [Pod]
    exclude:
      any:
        - resources:
            namespaces:
              - kube-system
              - argocd
              - cert-manager
              - external-secrets
              - openbao
    validate:
      message: >-
        [SCP-REG-001] 이미지는 registry.example.com 레지스트리에서만 가져올 수 있습니다.
      foreach:
        - list: "request.object.spec.containers"
          pattern:
            image: "registry.example.com/*"
```

#### 환경별 정책 분기 (namespaceSelector)

```yaml
rules:
  - name: require-digest-prod
    match:
      any:
        - resources:
            kinds: [Pod]
            namespaceSelector:
              matchExpressions:
                - key: environment
                  operator: In
                  values:
                    - prod
                    - production
    validate:
      message: "[SCP-REG-003] 운영 환경에서는 SHA256 다이제스트 필수"
      foreach:
        - list: "request.object.spec.containers"
          pattern:
            image: "*@sha256:*"
```

#### 필수 레이블 강제

```yaml
rules:
  - name: require-labels
    match:
      any:
        - resources:
            kinds: [Deployment, StatefulSet, DaemonSet]
    validate:
      message: "[SCP-LABEL-001] 필수 레이블 누락: environment, team, managed-by"
      pattern:
        metadata:
          labels:
            environment: "?*"
            team: "?*"
            managed-by: "?*"
```

#### Mutate 정책 (자동 주입)

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: add-default-labels
spec:
  rules:
    - name: add-managed-by
      match:
        any:
          - resources:
              kinds: [Deployment]
      mutate:
        patchStrategicMerge:
          metadata:
            labels:
              managed-by: "gitops"
```

#### Generate 정책 (네트워크 정책 자동 생성)

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: generate-network-policy
spec:
  rules:
    - name: default-deny
      match:
        any:
          - resources:
              kinds: [Namespace]
      generate:
        apiVersion: networking.k8s.io/v1
        kind: NetworkPolicy
        name: default-deny-all
        namespace: "{{request.object.metadata.name}}"
        data:
          spec:
            podSelector: {}
            policyTypes:
              - Ingress
              - Egress
```

### validationFailureAction 선택 기준

| 상황 | 권장 값 | 이유 |
|------|---------|------|
| 보안 필수 정책 (레지스트리, privileged) | `enforce` | 위반 즉시 차단 |
| 신규 정책 도입 초기 | `audit` | 기존 워크로드 영향 없이 위반 현황 파악 |
| 운영 환경 전용 정책 | `enforce` | namespaceSelector로 범위 제한 |
| 권장 사항 (readOnlyRootFilesystem) | `audit` | 강제하지 않고 현황 모니터링 |

---

## 4. Conftest Terraform Plan 정책 작성

Conftest는 `tofu plan -out=plan.tfplan && tofu show -json plan.tfplan` 으로 생성된 JSON에 Rego 정책을 적용합니다.

### 기본 구조

```rego
# 패키지는 반드시 terraform으로 지정 (CI에서 --namespace terraform 사용)
package terraform

import future.keywords.in
import future.keywords.if

# ============================================================
# 허용값 상수
# ============================================================
allowed_regions := {"kr-west1", "kr-east1"}
required_tags   := {"environment", "managed-by", "team"}

# ============================================================
# deny: CI를 실패시키는 규칙
# ============================================================
deny[msg] {
    resource := input.resource_changes[_]
    resource.change.actions[_] in {"create", "update"}

    region := resource.change.after.region
    region != null
    not region in allowed_regions

    msg := sprintf(
        "[SCP-TF-001] 미허용 리전 '%s': 리소스 '%s'. 허용 리전: %v",
        [region, resource.address, allowed_regions]
    )
}

# ============================================================
# warn: CI를 실패시키지 않는 경고 규칙
# ============================================================
warn[msg] {
    resource := input.resource_changes[_]
    resource.change.actions[_] in {"create", "update"}

    tags := object.get(resource.change.after, "tags", {})
    some required_tag in required_tags
    not tags[required_tag]

    msg := sprintf(
        "[SCP-TF-002] 필수 태그 누락: 리소스 '%s'에 '%s' 태그가 없습니다.",
        [resource.address, required_tag]
    )
}
```

### Terraform Plan JSON 구조 이해

Conftest 정책 작성 시 plan JSON의 구조를 알아야 합니다.

```json
{
  "resource_changes": [
    {
      "address": "module.vpc.samsungcloudplatformv2_vpc_vpc.main",
      "type": "samsungcloudplatformv2_vpc_vpc",
      "change": {
        "actions": ["create"],
        "after": {
          "region": "kr-west1",
          "tags": {
            "environment": "dev",
            "managed-by": "tofu"
          }
        }
      }
    }
  ]
}
```

### 자주 쓰는 Conftest 패턴

#### 리소스 타입별 필터링

```rego
# VM만 대상으로 하는 규칙
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "samsungcloudplatformv2_virtualserver_virtual_server"
    resource.change.actions[_] in {"create", "update"}

    # boot_volume size 검증
    size := resource.change.after.boot_volume[0].size
    size < 16

    msg := sprintf(
        "[SCP-TF-010] VM 부트 볼륨 최소 크기 미달: '%s'의 boot_volume.size=%d (최소 16GB)",
        [resource.address, size]
    )
}
```

#### 삭제 작업 경고

```rego
warn[msg] {
    resource := input.resource_changes[_]
    "delete" in resource.change.actions

    msg := sprintf(
        "[SCP-TF-003] 리소스 삭제 예정: '%s' (%s). 의도된 변경인지 확인하세요.",
        [resource.address, resource.type]
    )
}
```

---

## 5. 정책 테스트 작성

### OPA 단위 테스트

테스트 파일은 `{정책명}_test.rego` 형식으로 작성합니다.

```rego
package scp.security_test

import future.keywords.if
import future.keywords.in

import data.scp.security

# ============================================================
# 테스트 헬퍼 — 공통 입력 생성 함수
# ============================================================

# 미승인 레지스트리 이미지를 가진 파드 생성
make_pod_with_image(image) := {
    "review": {
        "object": {
            "kind": "Pod",
            "metadata": {
                "name": "test-pod",
                "namespace": "default",
            },
            "spec": {
                "containers": [{
                    "name": "app",
                    "image": image,
                }],
            },
        },
    },
}

# ============================================================
# 테스트 케이스
# ============================================================

# 미승인 레지스트리 — deny 발생해야 함
test_deny_external_registry if {
    input := make_pod_with_image("docker.io/nginx:1.25")
    count(security.deny) > 0 with input as input
}

# 승인된 레지스트리 — deny 없어야 함
test_allow_harbor_registry if {
    input := make_pod_with_image("registry.example.com/myapp:v1.0.0")
    count(security.deny) == 0 with input as input
}

# latest 태그 — 운영 네임스페이스에서 deny 발생해야 함
test_deny_latest_tag_in_prod if {
    input := {
        "review": {
            "object": {
                "kind": "Deployment",
                "metadata": {
                    "name": "app",
                    "namespace": "prod",
                },
                "spec": {
                    "template": {
                        "spec": {
                            "containers": [{
                                "name": "app",
                                "image": "registry.example.com/myapp:latest",
                            }],
                        },
                    },
                },
            },
        },
    }
    count(security.deny) > 0 with input as input
}

# privileged 컨테이너 — deny 발생해야 함
test_deny_privileged_container if {
    input := {
        "review": {
            "object": {
                "kind": "Pod",
                "metadata": {
                    "name": "test",
                    "namespace": "default",
                    "annotations": {},
                },
                "spec": {
                    "containers": [{
                        "name": "app",
                        "image": "registry.example.com/app:v1",
                        "securityContext": {
                            "privileged": true,
                        },
                    }],
                },
            },
        },
    }
    count(security.deny) > 0 with input as input
}

# 승인 어노테이션 있는 privileged — deny 없어야 함
test_allow_approved_privileged if {
    input := {
        "review": {
            "object": {
                "kind": "Pod",
                "metadata": {
                    "name": "test",
                    "namespace": "default",
                    "annotations": {
                        "scp.skcc.com/privileged-approved": "true",
                        "scp.skcc.com/security-review-completed": "true",
                    },
                },
                "spec": {
                    "containers": [{
                        "name": "app",
                        "image": "registry.example.com/app:v1",
                        "securityContext": {
                            "privileged": true,
                        },
                    }],
                },
            },
        },
    }
    count(security.deny) == 0 with input as input
}
```

### 테스트 실행 명령

```bash
# 전체 OPA 테스트 실행
opa test policies/opa/ --verbose --coverage

# 특정 파일만 테스트
opa test policies/opa/security.rego policies/opa/security_test.rego --verbose

# 커버리지 확인 (목표: 80% 이상)
opa test policies/opa/ --coverage --format json | jq '.coverage'

# 정책 문법 검사
opa check policies/opa/security.rego
```

### Kyverno CLI 테스트

```bash
# 정책을 매니페스트에 적용해 검증
kyverno apply policies/kyverno/restrict-registries.yaml \
  --resource app-manifests/base/

# 특정 리소스 파일만 검증
kyverno apply policies/kyverno/ \
  --resource path/to/my-deployment.yaml \
  --detailed-results

# 정책 문법 검사 (파싱만)
kyverno apply policies/kyverno/ --detailed-results
```

### Conftest 테스트

```bash
# Terraform plan JSON으로 Conftest 검증
cd environments
tofu plan -var-file=dev.tfvars -out=dev.tfplan
tofu show -json dev.tfplan > /tmp/dev-plan.json

conftest test /tmp/dev-plan.json \
  --policy ../policies/conftest/ \
  --namespace terraform

# 여러 환경 동시 검증
for env in dev staging prod; do
  echo "=== $env 환경 검증 ==="
  conftest test /tmp/${env}-plan.json \
    --policy ../policies/conftest/ \
    --namespace terraform
done
```

---

## 6. CI/CD 정책 검증 통합

### GitHub Actions 트리거 조건

정책 검증 워크플로우(`.github/workflows/policy-check.yaml`)는 다음 경로 변경 시에만 실행됩니다.

```yaml
paths:
  - 'environments/**'   # Terraform 환경 설정
  - 'modules/**'        # Terraform 모듈
  - 'policies/**'       # 정책 파일
  - 'app-manifests/**'  # Kubernetes 매니페스트
  - 'cluster-services/**'
  - 'gitops-control-plane/**'
```

### 검증 단계별 실행 조건

| 잡 | 실행 조건 | 설명 |
|----|-----------|------|
| `opa-test` | infra 또는 policy 변경 | OPA Rego 단위 테스트 |
| `kyverno-validate` | gitops 또는 policy 변경 | Kyverno 정책 검증 |
| `conftest-check` | infra 또는 policy 변경 | Terraform plan 정책 체크 |

### 도구 버전 (CI 고정값)

```yaml
env:
  OPA_VERSION:      "0.66.0"
  CONFTEST_VERSION: "0.58.0"
  KYVERNO_VERSION:  "v1.17.1"
  TOFU_VERSION:     "1.11.5"
```

### 새 정책 추가 시 CI 체크리스트

1. `policies/opa/` 에 `.rego` 파일 추가
2. 같은 디렉토리에 `_test.rego` 파일 추가 (OPA 단위 테스트)
3. `opa check policies/opa/새파일.rego` 로 문법 검사
4. `opa test policies/opa/` 로 모든 테스트 통과 확인
5. Kyverno 정책은 `kyverno apply` 로 로컬 검증
6. PR 생성 시 CI가 자동으로 전체 정책 검증 실행

### 로컬에서 CI와 동일한 검증 실행

```bash
# OPA 설치 (macOS)
brew install opa

# Kyverno CLI 설치
brew install kyverno

# Conftest 설치
brew install conftest

# 전체 정책 검증 (CI와 동일)
/usr/bin/make policy-test

# 개별 실행
opa test policies/opa/ --verbose
kyverno apply policies/kyverno/ --resource app-manifests/base/
```

---

## 7. 정책 디버깅

### OPA REPL로 정책 대화형 테스트

```bash
# REPL 시작
opa run policies/opa/

# REPL 내에서 테스트 입력 설정
> input := {"review": {"object": {"kind": "Pod", "metadata": {"name": "test", "namespace": "default"}, "spec": {"containers": [{"name": "app", "image": "docker.io/nginx:latest"}]}}}}

# 규칙 평가
> data.scp.security.deny
```

### OPA eval로 단일 표현식 평가

```bash
# 특정 규칙만 평가
opa eval \
  --input /tmp/test-input.json \
  --data policies/opa/ \
  "data.scp.security.deny"

# 상세 추적 (왜 deny가 발생했는지 확인)
opa eval \
  --input /tmp/test-input.json \
  --data policies/opa/ \
  --explain full \
  "data.scp.security.deny"
```

### Kyverno 정책 디버깅

```bash
# 상세 결과 출력
kyverno apply policies/kyverno/restrict-registries.yaml \
  --resource /tmp/test-pod.yaml \
  --detailed-results \
  --audit-warn

# 특정 정책만 적용
kyverno apply policies/kyverno/require-labels.yaml \
  --resource /tmp/my-deploy.yaml
```

### Conftest 상세 출력

```bash
# 상세 출력 모드
conftest test /tmp/plan.json \
  --policy policies/conftest/ \
  --namespace terraform \
  --output json | jq '.[].failures[]'

# 경고만 확인
conftest test /tmp/plan.json \
  --policy policies/conftest/ \
  --namespace terraform \
  --output json | jq '.[].warnings[]'
```

### 자주 발생하는 정책 오류와 해결책

| 오류 | 원인 | 해결책 |
|------|------|--------|
| `undefined ref: data.lib.scp` | 공통 라이브러리 경로 누락 | `opa test policies/opa/` (lib 포함) |
| `rego_parse_error` | Rego 문법 오류 | `opa check` 로 문법 확인 |
| `kyverno apply` 실패 | YAML 구조 오류 | `kubectl apply --dry-run=client` 확인 |
| Conftest 패키지 불일치 | `package terraform` 누락 | 파일 첫 줄 `package terraform` 확인 |
| CI에서만 테스트 실패 | 라이브러리 경로 차이 | `opa test policies/opa/` (전체 경로) 사용 |

---

## 관련 문서

| 문서 | 내용 |
|------|------|
| [ARCHITECTURE.md](../ARCHITECTURE.md) | 정책 레이어 아키텍처 설명 |
| [scp-provider-guide.md](./scp-provider-guide.md) | SCP Provider 사용 가이드 |
| [policies/opa/README.md](../../policies/opa/README.md) | OPA 정책 상세 설명 |

---

> 마지막 업데이트: 2026-03-09
