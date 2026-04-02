<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 -->

# policies/kyverno/ — Kyverno ClusterPolicy (K8s 어드미션 컨트롤)

## Purpose

Kyverno ClusterPolicy로 쿠버네티스 클러스터 어드미션 컨트롤을 구현합니다.
Pod 생성 시점에 리소스 제약, 레지스트리, 보안 컨텍스트 등을 강제합니다.
OPA와 달리 YAML 기반으로 작성되며, validate/mutate/generate 규칙을 지원합니다.

## Key Files

| 파일 | 규칙 유형 | 설명 |
|------|----------|------|
| `disallow-latest-tag.yaml` | validate (deny) | latest 태그 사용 금지 |
| `disallow-default-namespace.yaml` | validate (deny) | default 네임스페이스 사용 금지 |
| `require-labels.yaml` | validate (deny) | 필수 레이블(app, environment, team) 검증 |
| `require-run-as-nonroot.yaml` | validate (deny) | runAsNonRoot: true 필수 |
| `require-readonly-rootfs.yaml` | validate (deny) | readOnlyRootFilesystem: true 필수 |
| `restrict-registries.yaml` | validate (audit) | harbor.scp.internal만 허용 |
| `restrict-host-ports.yaml` | validate (deny) | 호스트 포트 바인딩 금지 |
| `restrict-volume-types.yaml` | validate (deny) | hostPath, emptyDir 제한 |
| `require-network-policy.yaml` | validate (audit) | 네트워크 정책 요구 |
| `require-probes.yaml` | validate (audit) | livenessProbe, readinessProbe 요구 |
| `require-resource-limits.yaml` | validate (deny) | CPU/메모리 limit 필수 |
| `restrict-privilege-escalation.yaml` | validate (deny) | allowPrivilegeEscalation: false 필수 |

## ClusterPolicy 구조

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: policy-name
spec:
  # 적용 대상 설정
  validationFailureAction: audit|enforce
  rules:
    - name: rule-name
      match:
        resources:
          kinds:
            - Pod
            - Deployment
      validate:
        message: "정책 위반 메시지"
        pattern: |
          spec:
            containers:
              - image: harbor.scp.internal/*
```

## For AI Agents

### Working In This Directory

**Kyverno Rules 타입:**

1. **validate** — 리소스 검증 (deny/audit)
   - `validationFailureAction: enforce` → Pod 생성 차단
   - `validationFailureAction: audit` → 로그만 기록

2. **mutate** — 리소스 자동 수정 (예: 기본값 설정)

3. **generate** — 자동 리소스 생성 (예: NetworkPolicy 생성)

**정책 작성 패턴:**

```yaml
# ✅ 올바른 패턴: 컨테이너 보안 컨텍스트 검증
spec:
  containers:
    - securityContext:
        runAsNonRoot: true
        readOnlyRootFilesystem: true
        allowPrivilegeEscalation: false
```

```yaml
# ❌ 틀린 패턴: Pod 수준 securityContext (컨테이너 수준 필수)
spec:
  securityContext:
    runAsNonRoot: true  # ← Pod 수준은 충분하지 않음
```

### Testing Requirements

**로컬 Kyverno CLI 검증:**

```bash
# Kyverno CLI 설치 (macOS)
curl -L https://github.com/kyverno/kyverno/releases/download/v1.17.1/kyverno-cli_v1.17.1_darwin_x86_64.tar.gz | tar xz

# 정책 검증
kyverno apply policies/kyverno/disallow-latest-tag.yaml \
  --resource <(kubectl get pod -o yaml)

# 전체 정책 검증
for policy in policies/kyverno/*.yaml; do
  kyverno apply "$policy" --resource sample.yaml
done
```

**정책 테스트 체크리스트:**

- [ ] 정책이 제한하려는 리소스 샘플로 테스트
- [ ] 정책이 허용하려는 리소스 샘플로 테스트
- [ ] 모든 워크로드 타입(Pod, Deployment, StatefulSet, DaemonSet, Job) 테스트
- [ ] `validationFailureAction` 설정 확인 (prod는 enforce, dev는 audit)

### Common Patterns

**1. 이미지 레지스트리 검증 (restrict-registries.yaml)**

```yaml
spec:
  containers:
    - image: harbor.scp.internal/*
```

**2. 보안 컨텍스트 필수화 (require-run-as-nonroot.yaml, require-readonly-rootfs.yaml)**

```yaml
spec:
  containers:
    - securityContext:
        runAsNonRoot: true
        readOnlyRootFilesystem: true
        allowPrivilegeEscalation: false
```

**3. 필수 레이블 (require-labels.yaml)**

```yaml
metadata:
  labels:
    app: "?*"              # 필수
    environment: "?*"      # 필수 (prod/staging/dev)
    team: "?*"             # 필수
```

**4. 리소스 제한 (require-resource-limits.yaml)**

```yaml
spec:
  containers:
    - resources:
        limits:
          cpu: "?*"
          memory: "?*"
        requests:
          cpu: "?*"
          memory: "?*"
```

**5. audit vs enforce 설정 (정책별)**

```yaml
# 운영 환경: enforce (차단)
validationFailureAction: enforce

# 개발 환경: audit (로그만)
validationFailureAction: audit
```

## Policy Severity Levels

| 정책 | validationFailureAction | 이유 |
|------|------------------------|------|
| disallow-latest-tag | enforce | 재현성 위반 — 차단 필수 |
| require-run-as-nonroot | enforce | 보안 취약점 — 차단 필수 |
| require-readonly-rootfs | enforce | 보안 취약점 — 차단 필수 |
| restrict-registries | audit | 신규 이미지 도입 시 감시 모드 |
| require-resource-limits | enforce | 비용 제어 — 차단 필수 |
| require-labels | enforce | 운영 표준 — 차단 필수 |
| require-network-policy | audit | 점진적 도입 — 감시 모드 |
| require-probes | audit | 권장 사항 — 감시 모드 |

## Dependencies

| 의존성 | 역할 |
|--------|------|
| Kyverno v1.17+ | ClusterPolicy 실행 엔진 |
| K8s API Server Webhook | ValidatingAdmissionWebhook으로 정책 적용 |
| Harbor Registry | 이미지 레지스트리 검증 |

## 정책 추가 시 체크리스트

- [ ] 정책명: `<action>-<target>` 형식 (예: `disallow-latest-tag`, `require-labels`)
- [ ] `validationFailureAction` 설정: audit(감시) vs enforce(차단) 명확히
- [ ] 메시지: 한국어 + 위반 사항 + 해결 방법
- [ ] 모든 워크로드 타입 포함: Pod, Deployment, StatefulSet, DaemonSet, Job, CronJob
- [ ] `kyverno apply` 명령으로 로컬 검증
- [ ] prod/staging/dev 환경별 정책 난이도 차등 설정
- [ ] 예외 케이스가 있으면 `matchResources.exclude` 명시
