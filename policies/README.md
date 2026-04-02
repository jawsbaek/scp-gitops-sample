# Policies — SCP 인프라 정책 거버넌스

정책 기반 인프라 거버넌스를 구현합니다. OPA/Conftest (IaC), Kyverno (쿠버네티스)를 이용해 보안, 비용, 데이터 주권 정책을 자동으로 검증합니다.

> **버전 기준**: SCP Provider v3.1.7, OpenTofu 1.11.5, OPA 0.66.0, Conftest 0.58.0, Kyverno v1.17.1

---

## 정책 계층 구조

```mermaid
flowchart TD
    subgraph CI["CI 파이프라인 (사전 차단)"]
        direction TB
        PR[Pull Request] --> Conftest
        Conftest["Conftest\n(policies/conftest/terraform.rego)\ntofu plan JSON 검증"]
        Conftest --> OPA
        OPA["OPA 단위 테스트\n(policies/opa/*_test.rego)\n31개 테스트"]
    end

    subgraph K8S["Kubernetes 런타임 (실시간 차단)"]
        direction TB
        Deploy[kubectl apply] --> Kyverno
        Kyverno["Kyverno Admission Controller\n(policies/kyverno/*.yaml)"]
        Kyverno --> Enforce["enforce 모드\n배포 즉시 차단"]
        Kyverno --> Audit["audit 모드\n경고만 기록"]
    end

    CI -->|"인프라 코드\n검증 통과 후 머지"| Merge[main 브랜치]
    Merge -->|"GitOps 동기화\nArgo CD"| K8S

    style CI fill:#e8f4fd,stroke:#2196F3
    style K8S fill:#e8f5e9,stroke:#4CAF50
    style Enforce fill:#ffebee,stroke:#f44336
    style Audit fill:#fff9c4,stroke:#FF9800
```

### 도구별 역할 요약

| 도구 | 실행 시점 | 검증 대상 | 위반 시 효과 |
|------|-----------|-----------|-------------|
| **Conftest** | CI — PR 생성 시 | Terraform plan JSON | PR 머지 차단 |
| **OPA 단위 테스트** | CI — PR 생성 시 | Rego 정책 로직 | PR 머지 차단 |
| **Kyverno (enforce)** | 런타임 Admission | K8s 리소스 | 배포 즉시 차단 |
| **Kyverno (audit)** | 런타임 Admission | K8s 리소스 | PolicyReport에 기록 |

---

## 디렉토리 구조

```
policies/
├── opa/                          # OPA Rego 정책 + 단위 테스트
│   ├── security.rego             # 보안 그룹 / 암호화 / 포트 정책
│   ├── security_test.rego        # security.rego 단위 테스트
│   ├── data-sovereignty.rego     # 리전 제한 / 데이터 주권 정책
│   ├── data_sovereignty_test.rego
│   ├── networking.rego           # VPC CIDR / 서브넷 정책
│   ├── networking_test.rego
│   ├── cost-control.rego         # 인스턴스 타입 / 스토리지 정책
│   ├── cost_control_test.rego
│   └── lib/                      # 공통 헬퍼 함수
├── kyverno/                      # Kyverno ClusterPolicy YAML
│   ├── disallow-default-namespace.yaml
│   ├── disallow-latest-tag.yaml
│   ├── require-labels.yaml
│   ├── require-network-policy.yaml
│   ├── require-probes.yaml
│   ├── require-readonly-rootfs.yaml
│   ├── require-run-as-nonroot.yaml
│   ├── resource-limits.yaml
│   ├── restrict-host-ports.yaml
│   ├── restrict-registries.yaml
│   └── restrict-volume-types.yaml
└── conftest/
    └── terraform/
        └── terraform.rego        # Conftest용 통합 Rego (CI에서 사용)
```

---

## OPA / Conftest (Infrastructure as Code)

### 개요

Terraform 계획(`tofu plan`)을 JSON으로 변환한 후 Rego 정책으로 검증합니다.
CI 파이프라인에서 실행되어 정책 위반 코드가 main 브랜치에 머지되는 것을 방지합니다.

### 정책 파일별 적용 대상 및 효과

| 정책 파일 | 적용 리소스 타입 | 주요 검증 내용 | 위반 수준 |
|-----------|----------------|---------------|----------|
| `security.rego` | `samsungcloudplatformv2_security_group_rule` | 0.0.0.0/0 인그레스 금지, SSH/RDP/Telnet/FTP 차단 | deny (차단) |
| `data-sovereignty.rego` | 모든 SCP 리소스 | kr-west1/kr-east1 외 리전 사용 금지 | deny (차단) |
| `networking.rego` | VPC, 서브넷, 보안 그룹 | RFC 1918 사설 CIDR만 허용, 공개 IP 차단 | deny (차단) |
| `cost-control.rego` | VM, DB, CronJob | 비승인 인스턴스 타입, 1TB 이상 스토리지 | warn (경고) |

---

#### `security.rego`

SCP 인프라 보안 정책.

**검증 규칙**:
- 보안 그룹: 0.0.0.0/0 인그레스 금지 (SSH, RDP 포함)
- 암호화: RDS 암호화 필수
- 방화벽: 상태 저장 방화벽 규칙 권장
- 포트: 불안전한 포트(Telnet 23, FTP 21 등) 차단

**위반 예시**:
```hcl
# 위반: 0.0.0.0/0에서 SSH 허용
resource "samsungcloudplatformv2_security_group_rule" "bad" {
  cidr_ip   = "0.0.0.0/0"
  from_port = 22
  to_port   = 22
}
```

---

#### `data-sovereignty.rego`

데이터 주권 정책 (리전 제한).

**검증 규칙**:
- 허용 리전: `kr-west1`, `kr-east1`만
- 금지 리전: kr-west2, kr-central, 외부 클라우드 리전 일체
- 모든 리소스는 명시적 리전 설정 필수

**위반 예시**:
```hcl
# 위반: 미지원 리전 사용
provider "samsungcloudplatformv2" {
  region = "kr-central-1"
}
```

---

#### `networking.rego`

네트워크 정책.

**검증 규칙**:
- VPC CIDR: RFC 1918 사설 주소 범위만 허용 (10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16)
- 서브넷: VPC CIDR 내에 포함되어야 함
- 보안 그룹 규칙: CIDR 또는 보안 그룹 ID 필수 (all 금지)

**위반 예시**:
```hcl
# 위반: 공개 IP 범위를 VPC CIDR로 사용
resource "samsungcloudplatformv2_vpc" "bad" {
  cidr = "203.0.113.0/24"
}
```

---

#### `cost-control.rego`

비용 제어 정책.

**검증 규칙**:
- 인스턴스 타입: 승인된 `s1v{cpu}m{mem}` 형식만 허용
- 스토리지: 1 TB 이상 시 경고
- NAT 게이트웨이: 최소 개수 권장

**승인된 인스턴스 타입**:

| 타입 | vCPU | 메모리 | 용도 |
|------|------|--------|------|
| `s1v2m4` | 2 | 4 GB | Squid Proxy, 소형 VM |
| `s1v4m8` | 4 | 8 GB | Bastion, system-pool (staging) |
| `s1v8m16` | 8 | 16 GB | system/app/signoz/ai-pool |
| `s1v16m32` | 16 | 32 GB | batch-pool (prod) |

---

### OPA 단위 테스트 실행

```bash
# 전체 단위 테스트 (31개)
opa test policies/opa/ -v

# 특정 파일만
opa test policies/opa/security.rego policies/opa/security_test.rego -v
```

---

## Kyverno (Kubernetes)

### 개요

Kubernetes API 서버에 Admission Controller로 통합되어 실시간으로 Pod, Deployment 등을 검증합니다.
정책 위반 리소스는 배포 차단(enforce) 또는 경고(audit) 처리됩니다.

### 정책 파일별 적용 대상 및 효과

| 정책 파일 | 적용 리소스 | 적용 환경 | 모드 | 주요 규칙 |
|-----------|------------|----------|------|----------|
| `disallow-default-namespace.yaml` | Pod, Deployment 등 | 전체 | enforce | default 네임스페이스 금지 |
| `disallow-latest-tag.yaml` | Pod | 전체 | enforce | latest/main/master 태그 금지 |
| `restrict-registries.yaml` | Pod | 전체 | audit | `registry.example.com/*` 전용 |
| `require-labels.yaml` | Pod | prod | enforce | app/environment/team/version 레이블 필수 |
| `resource-limits.yaml` | Pod | 전체 | enforce | CPU/메모리 requests/limits 필수 |
| `require-probes.yaml` | Pod | staging, prod | enforce | readinessProbe/livenessProbe 필수 |
| `require-run-as-nonroot.yaml` | Pod | staging, prod | enforce | runAsNonRoot: true 필수 |
| `require-readonly-rootfs.yaml` | Pod | staging, prod | enforce | readOnlyRootFilesystem: true 필수 |
| `require-network-policy.yaml` | Pod | 전체 | enforce | NetworkPolicy 존재 필수 |
| `restrict-host-ports.yaml` | Pod | 전체 | enforce | hostPort 직접 바인딩 금지 |
| `restrict-volume-types.yaml` | Pod | 전체 | enforce | hostPath 볼륨 마운트 금지 |

---

#### `disallow-default-namespace.yaml`

기본 네임스페이스 사용 금지.

```yaml
# 위반
metadata:
  name: my-pod
  # namespace 미지정 → default로 동작

# 수정
metadata:
  name: my-pod
  namespace: my-app-ns
```

---

#### `restrict-registries.yaml`

이미지 레지스트리 제한. Harbor 레지스트리(`registry.example.com/*`) 전용.

```yaml
# 위반
containers:
- image: docker.io/nginx:latest
- image: gcr.io/my-project/app:v1

# 수정
containers:
- image: registry.example.com/library/nginx:1.24.0
- image: registry.example.com/apps/my-app:v1.2.3
```

---

#### `disallow-latest-tag.yaml`

`latest`, `main`, `master` 태그 금지. 반드시 고정 버전 태그 사용.

```yaml
# 위반
image: registry.example.com/app:latest

# 수정
image: registry.example.com/app:v1.2.3
```

---

#### `require-labels.yaml`

필수 레이블 검증. prod 환경 Pod에 아래 네 가지 레이블 필수.

| 레이블 | 예시 값 |
|--------|---------|
| `app` | `my-service` |
| `environment` | `dev`, `staging`, `prod` |
| `team` | `platform` |
| `version` | `v1.0.0` |

```yaml
# 수정
metadata:
  labels:
    app: my-app
    environment: prod
    team: platform
    version: v1.0.0
```

---

#### `resource-limits.yaml`

모든 컨테이너에 CPU/메모리 requests/limits 정의 필수.

```yaml
# 수정
resources:
  requests:
    cpu: "100m"
    memory: "256Mi"
  limits:
    cpu: "1000m"
    memory: "1Gi"
```

---

#### `require-probes.yaml`

staging/prod에서 readinessProbe 및 livenessProbe 필수.

```yaml
# 수정
livenessProbe:
  httpGet:
    path: /health
    port: 8080
  initialDelaySeconds: 10
  periodSeconds: 10
readinessProbe:
  httpGet:
    path: /ready
    port: 8080
  initialDelaySeconds: 5
  periodSeconds: 5
```

---

#### `require-run-as-nonroot.yaml` / `require-readonly-rootfs.yaml`

staging/prod에서 root 실행 금지 및 루트 파일시스템 읽기 전용 강제.

```yaml
# 수정
spec:
  securityContext:
    runAsNonRoot: true
    runAsUser: 1000
    fsGroup: 1000
  containers:
  - name: app
    securityContext:
      readOnlyRootFilesystem: true
      allowPrivilegeEscalation: false
```

---

## Conftest (Terraform)

### 개요

`tofu plan` 결과를 JSON으로 변환하여 OPA Rego 정책을 로컬에서 빠르게 검증합니다.
CI 파이프라인과 동일한 규칙을 개발 환경에서 즉시 확인할 수 있습니다.

### 사용 방법

```bash
# 1. Terraform plan 생성
cd environments
tofu plan -out=dev.tfplan -var-file=dev.tfvars

# 2. JSON으로 변환
tofu show -json dev.tfplan > dev_plan.json

# 3. Conftest로 검증
conftest test dev_plan.json -p ../policies/conftest/terraform/

# 또는 Makefile 사용 (plan 파일이 있어야 함)
/usr/bin/make conftest-check ENV=dev
```

---

## 정책 적용 환경

### 개발 (dev)

| 도구 | 모드 | 효과 |
|------|------|------|
| Conftest / OPA | 검증 수행 | 실패해도 PR 차단 없음 (warn 처리) |
| Kyverno | audit | 위반 시 경고(PolicyReport)만 기록 |

### 스테이징 (staging)

| 도구 | 모드 | 효과 |
|------|------|------|
| Conftest / OPA | enforce | 검증 실패 시 PR 머지 차단 |
| Kyverno | enforce | 위반 리소스 배포 즉시 차단 |

### 프로덕션 (prod)

| 도구 | 모드 | 효과 |
|------|------|------|
| Conftest / OPA | enforce | 검증 실패 시 PR 머지 차단 |
| Kyverno | enforce | 위반 리소스 배포 즉시 차단 (가장 엄격) |

---

## CI/CD에서 정책 검증 단계

GitHub Actions `policy-check.yaml` 워크플로우는 PR 생성 시 자동으로 실행됩니다.

```
PR 생성
  └─ detect-changes (경로 감지)
       ├─ infra 변경 (environments/**, modules/**)
       │    ├─ tofu init + plan
       │    ├─ Conftest 검증 (policies/conftest/terraform/)
       │    └─ OPA 단위 테스트 (policies/opa/*_test.rego)
       ├─ policy 변경 (policies/**)
       │    └─ OPA 단위 테스트
       └─ gitops 변경 (app-manifests/**, cluster-services/**)
            └─ Kyverno dry-run 검증
```

### 각 단계 상세

**1. Terraform 플랜 생성**
```yaml
- name: Terraform Plan
  run: tofu plan -var-file="${{ env.ENVIRONMENT }}.tfvars" -out=tfplan.binary
```

**2. JSON 변환 및 Conftest 검증**
```yaml
- name: Convert to JSON
  run: tofu show -json tfplan.binary > tfplan.json

- name: Conftest Validation
  run: conftest test tfplan.json -p policies/conftest/terraform/
```

**3. OPA 단위 테스트**
```yaml
- name: OPA Unit Tests
  run: opa test policies/opa/ -v
```

**4. Kyverno dry-run (GitOps 변경 시)**
```yaml
- name: Kyverno Dry-run
  run: |
    kyverno apply policies/kyverno/ \
      --resource app-manifests/ \
      --detailed-results
```

---

## 정책 위반 시 대응 방법

### 1. Conftest/OPA 위반 (CI 파이프라인)

```bash
# 상세 출력으로 위반 내용 확인
conftest test tfplan.json -p policies/conftest/terraform/ -vv

# 특정 네임스페이스(패키지)만 검증
conftest test tfplan.json -p policies/conftest/terraform/ --namespace terraform

# 위반 발생 후 수정 → 재검증
/usr/bin/make plan ENV=dev
/usr/bin/make conftest-check ENV=dev
```

### 2. Kyverno 위반 (런타임)

```bash
# 적용된 정책 목록 확인
kubectl get clusterpolicies

# 특정 정책 상세 보기
kubectl describe clusterpolicy require-labels

# 정책 위반 보고서 확인
kubectl get policyreport -A
kubectl describe policyreport -n my-namespace

# Kyverno 컨트롤러 로그 확인
kubectl logs -n kyverno deployment/kyverno -f
```

### 3. 위반 해결 체크리스트

- [ ] `registry.example.com` 레지스트리 사용 여부
- [ ] 이미지 태그가 `latest`가 아닌 고정 버전인지
- [ ] `namespace` 명시 여부 (default 네임스페이스 사용 금지)
- [ ] 필수 레이블 4종 (`app`, `environment`, `team`, `version`) 포함 여부
- [ ] `resources.requests/limits` 정의 여부
- [ ] `securityContext.runAsNonRoot: true` 설정 여부 (staging/prod)
- [ ] `securityContext.readOnlyRootFilesystem: true` 설정 여부 (staging/prod)
- [ ] `livenessProbe` / `readinessProbe` 정의 여부 (staging/prod)

---

## 정책 예외 처리

특정 워크로드가 정책 요건을 충족할 수 없는 경우, 아래 방법으로 예외를 적용합니다.
**예외는 최소화하고 반드시 팀 리뷰를 거쳐야 합니다.**

### Kyverno 예외 — 어노테이션으로 특정 워크로드 제외

```yaml
# 방법 1: PolicyException 리소스 생성 (Kyverno v1.9+, 권장)
apiVersion: kyverno.io/v2
kind: PolicyException
metadata:
  name: allow-legacy-image
  namespace: legacy-ns
spec:
  exceptions:
  - policyName: restrict-registries
    ruleNames:
    - check-registry
  match:
    any:
    - resources:
        kinds:
        - Pod
        namespaces:
        - legacy-ns
        names:
        - legacy-app-*
```

```yaml
# 방법 2: 레이블로 특정 Pod 제외 (정책에서 exclude 설정 시)
metadata:
  labels:
    policy-exception: "restrict-registries"  # 정책 파일의 exclude 조건과 일치해야 함
```

### OPA/Conftest 예외 — Terraform 리소스 주석 방식

OPA Rego는 HCL 주석을 직접 읽지 않습니다.
예외가 필요한 경우 정책 파일에 명시적 허용 규칙을 추가하고, PR 설명에 사유를 기재합니다.

```rego
# policies/opa/security.rego 에 예외 허용 규칙 추가 예시
# 특정 리소스 주소에 대해 deny를 발생시키지 않음
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "samsungcloudplatformv2_security_group_rule"

    # 예외: 특정 리소스는 검증 제외
    not startswith(resource.address, "module.environment.samsungcloudplatformv2_security_group_rule.exception")

    resource.change.after.cidr_ip == "0.0.0.0/0"
    msg := sprintf("보안 위반: 0.0.0.0/0 인그레스 허용 금지 [%s]", [resource.address])
}
```

---

## 새 정책 추가 방법

### 1. OPA / Conftest (Terraform)

**파일**: `policies/opa/my-policy.rego`

```rego
package terraform

# deny 규칙: 정책 위반 시 메시지 반환
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "samsungcloudplatformv2_my_resource"
    resource.change.after.bad_property == true
    msg := sprintf(
        "정책 위반: bad_property는 false여야 합니다 [%s]",
        [resource.address]
    )
}

# warn 규칙 (선택): 경고만
warn[msg] {
    resource := input.resource_changes[_]
    resource.type == "samsungcloudplatformv2_my_resource"
    resource.change.after.property_size > 1000
    msg := sprintf("경고: property_size가 너무 큽니다 [%s]", [resource.address])
}
```

**단위 테스트**: `policies/opa/my_policy_test.rego`

```rego
package terraform

test_허용_케이스 {
    count(deny) == 0 with input as {
        "resource_changes": [{
            "type": "samsungcloudplatformv2_my_resource",
            "address": "my_resource.main",
            "change": {"after": {"bad_property": false}}
        }]
    }
}

test_차단_케이스 {
    count(deny) > 0 with input as {
        "resource_changes": [{
            "type": "samsungcloudplatformv2_my_resource",
            "address": "my_resource.main",
            "change": {"after": {"bad_property": true}}
        }]
    }
}
```

```bash
# 테스트 실행
opa test policies/opa/ -v
```

### 2. Kyverno (Kubernetes)

**파일**: `policies/kyverno/my-policy.yaml`

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: my-policy
  annotations:
    policies.kyverno.io/title: "정책 제목"
    policies.kyverno.io/description: "정책 설명"
spec:
  validationFailureAction: enforce  # enforce 또는 audit
  background: true
  rules:
  - name: check-my-rule
    match:
      any:
      - resources:
          kinds:
          - Pod
    exclude:
      any:
      - resources:
          namespaces:
          - kyverno
          - kube-system
    validate:
      message: "정책 위반: registry.example.com 레지스트리만 허용됩니다."
      pattern:
        spec:
          containers:
          - name: "?*"
            image: "registry.example.com/*"
```

```bash
# 로컬 dry-run 검증
kyverno apply policies/kyverno/my-policy.yaml \
  --resource path/to/test-pod.yaml \
  --detailed-results
```

---

## 트러블슈팅

### Conftest 검증 실패

```bash
# 상세 출력
conftest test tfplan.json -p policies/conftest/terraform/ -vv

# 특정 규칙만 실행
conftest test tfplan.json -p policies/conftest/terraform/ --namespace terraform

# JSON 구조 확인 (어떤 필드가 있는지 파악)
cat tfplan.json | jq '.resource_changes[0]'
```

### OPA 테스트 실패

```bash
# 상세 출력
opa test policies/opa/ -v --explain full

# 특정 파일만 테스트
opa test policies/opa/security.rego policies/opa/security_test.rego -v

# Rego playground (로컬)
opa run --server policies/opa/
```

### Kyverno 정책 확인

```bash
# 적용된 정책 목록
kubectl get clusterpolicies

# 정책 상세 보기
kubectl describe clusterpolicy require-labels

# 위반 보고서
kubectl get policyreport -A

# Kyverno 로그
kubectl logs -n kyverno deployment/kyverno
```

---

## 참고 자료

- [OPA 공식 문서](https://www.openpolicyagent.org/)
- [Conftest 공식 문서](https://www.conftest.dev/)
- [Kyverno 공식 문서](https://kyverno.io/)
- [Rego 언어 가이드](https://www.openpolicyagent.org/docs/latest/policy-language/)
- [Kyverno PolicyException](https://kyverno.io/docs/writing-policies/exceptions/)
