<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 -->

# policies/opa/ — OPA Rego 정책 (K8s 런타임)

## Purpose

OPA(Open Policy Agent) Rego 정책으로 쿠버네티스 런타임에서 클러스터 보안, 데이터 주권, 비용 제어, 네트워킹 규칙을 강제합니다.
이 정책들은 K8s Webhook으로 Pod, Deployment, StatefulSet 등 리소스 생성 시점에 검증됩니다.

## Key Files

| 파일 | 설명 | 역할 |
|------|------|------|
| `security.rego` | 컨테이너 이미지, 권한, root 사용자 검증 | 이미지 레지스트리, latest 태그, privileged 모드 차단 |
| `data-sovereignty.rego` | 데이터 주권 정책 (SCP 리전 검증) | 네임스페이스별 데이터 로컬라이제이션 강제 |
| `cost-control.rego` | 리소스 한계, Pod 복제본 제한 | 비용 제어 규칙 (warn 레벨) |
| `networking.rego` | 네트워크 정책 검증 | 네임스페이스 격리, 통신 규칙 |
| `lib/scp_helpers.rego` | 공통 헬퍼 함수 라이브러리 | `is_approved_registry()`, `is_production_namespace()` 등 |
| `security_test.rego` | security.rego 단위 테스트 (12개) | deny 규칙 검증 |
| `data_sovereignty_test.rego` | data-sovereignty.rego 테스트 (8개) | 리전 및 네임스페이스 검증 |
| `cost_control_test.rego` | cost-control.rego 테스트 (7개) | warn 규칙 검증 |
| `networking_test.rego` | networking.rego 테스트 | 네트워크 정책 검증 |

## Policies Overview

### 1. security.rego — SCP-SEC-* 정책
- **SCP-SEC-001**: 미승인 레지스트리 이미지 차단 (harbor.scp.internal만 허용)
- **SCP-SEC-002**: 운영 환경 latest 태그 차단
- **SCP-SEC-003**: privileged 모드 컨테이너 차단
- **SCP-SEC-004**: root 사용자(UID 0) 실행 차단
- **SCP-SEC-005**: runAsNonRoot 미설정 차단
- **SCP-SEC-006**: readOnlyRootFilesystem 미설정 차단
- **SCP-SEC-007**: allowPrivilegeEscalation 미설정 차단

### 2. data-sovereignty.rego — SCP-DS-* 정책
- **SCP-DS-001**: 허용 리전(kr-west1, kr-east1) 외 리전 리소스 차단
- **SCP-DS-002**: 데이터 주권 네임스페이스 검증 (데이터 로컬라이제이션)

### 3. cost-control.rego — SCP-COST-* 경고
- **SCP-COST-W01**: CPU 요청 미설정 경고
- **SCP-COST-W02**: 메모리 요청 미설정 경고
- **SCP-COST-W03**: Pod 복제본 1개 경고 (고가용성 미확보)

### 4. networking.rego — SCP-NET-* 정책
- **SCP-NET-001**: 네트워크 정책 부재 경고
- **SCP-NET-002**: 호스트 네트워크 사용 차단

## For AI Agents

### Working In This Directory

**Test Pattern — warn 규칙 검증 (set comprehension 주의)**

```rego
# ❌ 잘못된 패턴 (with modifier 전파 안 됨)
warns := cost_control.warn
some w in warns
contains(w, "SCP-COST-W01")

# ✅ 올바른 패턴 (with modifier를 set comprehension 내부로)
warns := cost_control.warn with input as inp
some w in warns
contains(w, "SCP-COST-W01")
```

**헬퍼 함수 사용**

```rego
import data.lib.scp

# 승인된 레지스트리 확인
scp.is_approved_registry("harbor.scp.internal/app:v1.0")  # true
scp.is_approved_registry("docker.io/nginx:latest")        # false

# 프로덕션 네임스페이스 확인
scp.is_production_namespace("prod")     # true
scp.is_production_namespace("dev")      # false

# 시스템 네임스페이스 (정책 면제)
scp.is_system_namespace("kube-system")  # true
```

### Testing Requirements

모든 정책 변경 시 반드시 단위 테스트 작성 및 실행:

```bash
# 전체 OPA 테스트 (CI에서 자동 실행)
opa test policies/opa/ -v

# 특정 파일만 테스트
opa test policies/opa/security.rego policies/opa/security_test.rego -v

# 단일 테스트만 실행 (디버깅)
opa test policies/opa/ -v -run 'test_deny_.*_latest_tag'
```

**테스트 작성 체크리스트:**
- [ ] 각 deny 규칙마다 최소 1개 위반 케이스 테스트
- [ ] 각 deny 규칙마다 최소 1개 통과 케이스 테스트
- [ ] warn 규칙은 set comprehension 내부에 with modifier 사용
- [ ] 테스트명은 `test_<rule_id>_<case_description>` 형식
- [ ] 예상 결과(deny, warn)를 명시적으로 검증

### Common Patterns

**1. 이미지 레지스트리 차단 (security.rego)**

```rego
# 모든 Pod, Deployment 등의 이미지 검증
deny[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet"}
    containers := get_all_containers(input.review.object)
    some container in containers
    image := container.image
    not is_approved_registry(image)
    msg := sprintf("[SCP-SEC-001] 미승인 레지스트리: %s", [image])
}
```

**2. 네임스페이스별 정책 제외 (lib/scp_helpers.rego)**

```rego
# 시스템 네임스페이스는 정책 면제
namespace := get_namespace(input.review.object)
not namespace in data.lib.scp.system_namespaces  # kube-*, istio-system 등
```

**3. 데이터 주권 리전 검증 (data-sovereignty.rego)**

```rego
# 리소스 레이블에서 리전 추출
region_label := input.metadata.labels.get("scp.region")
region_label in ["kr-west1", "kr-east1"]
```

**4. 비용 제어 경고 (cost-control.rego)**

```rego
warn[msg] {
    # 요청/제한이 모두 없으면 경고 (deny 아님)
    not container.resources.requests.cpu
    not container.resources.limits.cpu
    msg := "[SCP-COST-W01] CPU 요청 미설정"
}
```

## Dependencies

| 의존성 | 역할 |
|--------|------|
| `data.lib.scp.*` | 공통 헬퍼 (승인 레지스트리, 시스템 네임스페이스, 리전) |
| K8s API Server Webhook | OPA를 AdmissionReview로 호출 |
| Gatekeeper (선택) | OPA를 K8s 어드미션 컨트롤러로 배포 |
| OPA CLI (로컬 테스트) | `opa test` 명령으로 검증 |

## 정책 추가 시 체크리스트

- [ ] `_test.rego` 파일에 단위 테스트 작성 (최소 2개 케이스)
- [ ] 정책 ID: `SCP-{DOMAIN}-{NUMBER}` 형식 (SEC/DS/COST/NET)
- [ ] 정책 메시지: 한국어 + 정책 ID + 해결 방법 포함
- [ ] `lib/scp_helpers.rego`에 헬퍼 함수 추가 (필요 시)
- [ ] `opa test policies/opa/ -v` 로컬 실행 확인
- [ ] `security_test.rego` 형식과 일치하는지 확인
