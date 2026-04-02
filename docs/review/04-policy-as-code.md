# 리뷰 #4: Policy-as-Code 개선사항

> **범위**: `policies/opa/`, `policies/kyverno/`
> **발견일**: 2026-03-04
> **심각도 분포**: CRITICAL 4건 / HIGH 2건 / MEDIUM 2건

---

## 학습 포인트

이 프로젝트는 **OPA + Kyverno 이중 정책** 구조를 사용합니다.

```
policies/
├── opa/                     # OPA (Open Policy Agent) — Rego 언어
│   ├── security.rego        # 컨테이너 보안 (이미지, 권한, root)
│   ├── networking.rego      # 네트워크 정책 (LoadBalancer, Ingress)
│   ├── data-sovereignty.rego# 데이터 주권 (리전, 분류, 암호화)
│   └── cost-control.rego    # 비용 관리 (리소스 제한, GPU 승인)
└── kyverno/                 # Kyverno — Kubernetes 네이티브 정책
    ├── restrict-registries.yaml  # 이미지 레지스트리 제한
    ├── require-labels.yaml       # 필수 레이블 강제
    └── resource-limits.yaml      # 리소스 제한 강제
```

### OPA vs Kyverno 역할 분담

| | OPA (Gatekeeper) | Kyverno |
|---|---|---|
| **언어** | Rego (범용 정책 언어) | YAML (Kubernetes 네이티브) |
| **용도** | Terraform plan 검증, 복잡한 로직 | K8s 런타임 정책, 리소스 생성/변환 |
| **장점** | 강력한 표현력, 단위 테스트 가능 | 설정이 쉬움, generate/mutate 지원 |
| **이 프로젝트** | 보안, 네트워킹, 데이터 주권 | 레지스트리 제한, 레이블, 리소스 제한 |

---

## CRITICAL-01: OPA 레지스트리 검증에 서브도메인 우회 취약점

**파일**: `policies/opa/security.rego:201-204`

### 현재 코드

```rego
is_approved_registry(image) if {
    some registry in approved_registries
    startswith(image, registry)
}
```

`approved_registries`는:
```rego
approved_registries := {
    "registry.example.com",
    "service.example.internal",
}
```

### 취약점

`startswith("registry.example.com.evil.com/malware:v1", "registry.example.com")` → **true!**

공격자가 `registry.example.com.evil.com`이라는 도메인을 등록하면, 이 정책을 우회하여 **악성 이미지를 배포**할 수 있습니다.

### 학습: 문자열 매칭 vs 도메인 매칭

```rego
# 취약한 코드 (현재)
startswith(image, "registry.example.com")
# "registry.example.com.evil.com/malware" → PASS ❌

# 안전한 코드 (경계 문자 포함)
startswith(image, "registry.example.com/")
# "registry.example.com.evil.com/malware" → FAIL ✓
# "registry.example.com/myapp:v1.0.0"     → PASS ✓
```

### 수정 방법

```rego
is_approved_registry(image) if {
    some registry in approved_registries
    startswith(image, concat("", [registry, "/"]))
}
```

---

## CRITICAL-02: OPA 리전명이 CLAUDE.md와 불일치

**파일**: `policies/opa/data-sovereignty.rego:23-26`

### 현재 코드

```rego
allowed_regions := {
    "kr-central-1",    # SCP 서울 리전
    "kr-central-2",    # SCP 수원 리전
}
```

### 불일치 현황

| 위치 | 리전명 | 비고 |
|------|--------|------|
| **CLAUDE.md** | `KR-1`, `KR-2` | 공식 명칭 |
| **OPA 정책** | `kr-central-1`, `kr-central-2` | 소문자, 다른 형식 |
| **app-manifests (nodeAffinity)** | `kr-west-2`, `kr-east-1` | 완전히 다른 리전! |
| **Terraform 모듈** | `KR-1` (기본값) | CLAUDE.md와 일치 |

### 문제점

OPA 정책이 `kr-central-1`을 검증하는데, 실제 리소스의 어노테이션에 `KR-1`이 들어오면 **정책이 통과하지 못하거나**, 반대로 잘못된 리전이 통과합니다.

`data-sovereignty.rego` 규칙 2 (line 62-72)에서:
```rego
data_region := input.review.object.metadata.annotations["scp.skcc.com/data-region"]
not data_region in allowed_regions   # "KR-1" not in {"kr-central-1", "kr-central-2"} → DENY
```

**올바른 리전을 사용하는 리소스가 차단**되고, 리전 어노테이션이 없는 리소스는 규칙 1에서 별도 차단됩니다. 결과적으로 데이터 주권 정책이 **의도대로 작동하지 않습니다**.

### 수정 방법

SCP 공식 리전명으로 통일:
```rego
allowed_regions := {
    "KR-1",    # SCP 서울 리전
    "KR-2",    # SCP 수원 리전
}
```

---

## CRITICAL-03: Kyverno `latest` 태그 차단 로직이 작동하지 않음

**파일**: `policies/kyverno/restrict-registries.yaml:128-157`

### 현재 코드

```yaml
- name: disallow-latest-tag
  validate:
    foreach:
      - list: "request.object.spec.containers"
        deny:
          conditions:
            any:
              - key: "{{ element.image }}"
                operator: Equals
                value: "*:latest"           # ← 문제!
              - key: "{{ element.image | contains(@, ':') }}"
                operator: Equals
                value: "false"              # ← 문제!
```

### 문제점 1: `Equals`는 와일드카드를 지원하지 않음

```yaml
# 의도: "registry.example.com/app:latest"가 "*:latest" 패턴에 매칭
# 실제: "registry.example.com/app:latest" == "*:latest" → false (리터럴 비교)
```

Kyverno의 `Equals` 연산자는 **정확한 문자열 비교**입니다. 글로브 패턴(`*`)을 해석하지 않습니다. 따라서 `*:latest`라는 정확한 문자열을 가진 이미지만 차단하고, 실제 이미지는 모두 통과합니다.

### 문제점 2: JMESPath `contains` 결과 타입

```yaml
key: "{{ element.image | contains(@, ':') }}"
operator: Equals
value: "false"    # 문자열 "false"
```

JMESPath `contains()` 함수는 **boolean**(true/false)을 반환하지만, Kyverno condition에서 `value: "false"`는 **문자열**입니다. 타입 불일치로 조건이 항상 false가 됩니다.

### 학습: Kyverno deny 조건 올바른 작성법

```yaml
# 올바른 latest 태그 차단
deny:
  conditions:
    any:
      - key: "{{ element.image }}"
        operator: Equals
        value: "{{ element.image | split(@, ':') | [-1:] | [0] }}"
        # 이미지 태그를 추출하여 "latest"와 비교

# 또는 더 간단하게:
      - key: "{{ element.image | ends_with(@, ':latest') }}"
        operator: Equals
        value: true
```

---

## CRITICAL-04: Cosign 서명 키가 플레이스홀더

**파일**: `policies/kyverno/restrict-registries.yaml:200-206`

### 현재 코드

```yaml
publicKeys: |-
  -----BEGIN PUBLIC KEY-----
  # SCP CI/CD 파이프라인 서명 키 (실제 운영 시 교체 필요)
  MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAExxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
  xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx==
  -----END PUBLIC KEY-----
```

### 문제점

`xxxx` 값은 유효한 공개키가 아닙니다. `validationFailureAction: enforce`로 설정되어 있으므로:

1. 프로덕션 네임스페이스에서 **모든 이미지 배포가 실패**
2. 또는 Kyverno가 잘못된 키로 검증 실패 → Pod 생성 차단

### 학습: Cosign 이미지 서명 워크플로우

```
[빌드] → cosign sign --key cosign.key registry.example.com/app:v1.0.0
            ↓
[서명 저장] → OCI 레지스트리에 서명 아티팩트 저장
            ↓
[배포 시] → Kyverno가 공개키로 서명 검증
            → 검증 성공 → Pod 생성 허용
            → 검증 실패 → Pod 생성 차단
```

운영 전 반드시:
1. CI/CD 파이프라인에서 `cosign generate-key-pair`로 키 생성
2. 빌드 시 `cosign sign`으로 이미지 서명
3. 공개키를 Kyverno 정책에 설정

---

## HIGH-01: OPA 테스트 파일이 없음

**파일**: `policies/opa/` 디렉토리

### 현재 상태

```
policies/opa/
├── security.rego
├── networking.rego
├── data-sovereignty.rego
└── cost-control.rego
# *_test.rego 파일이 하나도 없음!
```

### 문제점

CI 워크플로우(`policy-check.yaml`)에서 `opa test policies/opa/`를 실행하지만, 테스트 파일이 없으면 **0건 테스트로 성공(exit 0)**합니다. 정책 로직 오류가 절대 발견되지 않습니다.

위에서 발견한 레지스트리 우회, 리전명 불일치 등의 버그도 **테스트가 있었다면 즉시 발견**되었을 것입니다.

### 학습: OPA 테스트 작성 예시

```rego
# security_test.rego
package scp.security

# 테스트: 승인된 레지스트리 이미지 허용
test_approved_registry_allowed {
    not deny with input as {
        "review": {
            "object": {
                "kind": "Deployment",
                "metadata": {"namespace": "dev-app"},
                "spec": {"template": {"spec": {
                    "containers": [{"name": "app", "image": "registry.example.com/myapp:v1.0.0"}]
                }}}
            }
        }
    }
}

# 테스트: 서브도메인 우회 공격 차단
test_subdomain_bypass_blocked {
    count(deny) > 0 with input as {
        "review": {
            "object": {
                "kind": "Deployment",
                "metadata": {"namespace": "dev-app"},
                "spec": {"template": {"spec": {
                    "containers": [{"name": "app", "image": "registry.example.com.evil.com/malware:v1"}]
                }}}
            }
        }
    }
}
```

---

## HIGH-02: Kyverno `vault`, `external-secrets` 네임스페이스 예외 누락

**파일**: `policies/kyverno/restrict-registries.yaml:34-51`

### OPA vs Kyverno 시스템 네임스페이스 비교

```
OPA (security.rego:25-34):         Kyverno (restrict-registries.yaml:34-51):
├── kube-system        ✓            ├── kube-system        ✓
├── kube-public        ✓            ├── kube-public        ✓ (kube-node-lease 없음)
├── kube-node-lease    ✓            ├── argocd             ✓
├── argocd             ✓            ├── istio-system        ✓
├── istio-system       ✓            └── cert-manager        ✓
├── cert-manager       ✓
├── external-secrets   ✓            ← Kyverno에 없음!
└── vault              ✓            ← Kyverno에 없음!
```

### 문제점

OPA에서는 예외인 `vault`와 `external-secrets` 네임스페이스가 Kyverno에서는 예외가 아닙니다. 이 네임스페이스의 Pod가 Harbor 외부 이미지를 사용하면 Kyverno가 차단합니다.

정책 간 일관성이 없으면 "OPA는 통과했는데 Kyverno가 차단" 같은 혼란이 발생합니다.

---

## MEDIUM-01: OPA root 사용자 검사가 Pod 레벨을 놓침

**파일**: `policies/opa/security.rego:96-112`

### 현재 코드

```rego
# 규칙 4: root 사용자 실행 차단
deny[msg] {
    # ...
    container.securityContext.runAsUser == 0
    # ← 컨테이너 레벨만 검사
}
```

### 문제점

Kubernetes에서 `runAsUser`는 **Pod 레벨과 컨테이너 레벨** 두 곳에서 설정 가능합니다:

```yaml
spec:
  securityContext:
    runAsUser: 0       # ← Pod 레벨 (여기서 root 설정 시 감지 못함)
  containers:
    - securityContext:
        runAsUser: 0   # ← 컨테이너 레벨 (여기만 검사)
```

Pod 레벨에서 `runAsUser: 0`을 설정하고 컨테이너 레벨에서 오버라이드하지 않으면, **root로 실행되지만 정책을 통과**합니다.

### 수정 방법

```rego
deny[msg] {
    # 컨테이너 레벨 검사 (기존)
    container.securityContext.runAsUser == 0
}

deny[msg] {
    # Pod 레벨 검사 (추가)
    pod_spec := get_pod_spec(input.review.object)
    pod_spec.securityContext.runAsUser == 0
}
```

---

## MEDIUM-02: Kyverno CPU 최솟값 검증의 단위 변환 오류

**파일**: `policies/kyverno/resource-limits.yaml:85-108`

### 현재 코드

```yaml
deny:
  conditions:
    any:
      - key: "{{ element.resources.requests.cpu | to_number(@) }}"
        operator: LessThan
        value: 10
```

### 문제점

CPU 값 "100m"을 `to_number()`로 변환하면:
- `"100m"` → 변환 실패 또는 `100` (문자 'm' 무시)
- `"0.1"` → `0.1`

의도는 "10m(=0.01 코어) 미만 차단"이지만, `100m`이 `100`으로 변환되면 **항상 통과**합니다.

### 학습: Kubernetes CPU 단위

| 표기 | 값 |
|------|-----|
| `1` | 1 코어 |
| `500m` | 0.5 코어 (500 밀리코어) |
| `100m` | 0.1 코어 |
| `10m` | 0.01 코어 |

Kyverno에서 CPU 비교 시에는 Kyverno 내장 함수나 적절한 변환 로직이 필요합니다.

---

## 정책 커버리지 요약

| 보안 요구사항 (CLAUDE.md) | OPA | Kyverno | 실효성 |
|---------------------------|:---:|:-------:|:------:|
| 내부 레지스트리만 사용 | O | O | **취약** (서브도메인 우회) |
| latest 태그 금지 | O | O | **미작동** (Kyverno 로직 오류) |
| SecurityContext 필수 | O | - | 부분 (Pod 레벨 누락) |
| KR-1/KR-2 리전만 허용 | O | - | **미작동** (리전명 불일치) |
| 필수 태그/레이블 | - | O | 동작 |
| 리소스 제한 필수 | - | O | 동작 (CPU 단위 문제) |
| 이미지 서명 검증 | - | O | **미작동** (플레이스홀더 키) |

**핵심 교훈**: 정책이 존재하는 것과 정책이 작동하는 것은 다릅니다. 테스트 없는 정책은 **거짓 안전감**을 줍니다.

---

## 다음 단계

- [05-cicd-automation.md](./05-cicd-automation.md) — GitHub Actions, Makefile, Git hooks
