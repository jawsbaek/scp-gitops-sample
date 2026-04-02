# 리뷰 #3: 클러스터 서비스 개선사항

> **범위**: `cluster-services/monitoring/`, `cluster-services/service-mesh/`, `cluster-services/logging/`
> **발견일**: 2026-03-04
> **심각도 분포**: HIGH 3건 / MEDIUM 3건

---

## 학습 포인트

클러스터 서비스는 모든 환경에 배포되는 **플랫폼 공통 인프라**입니다.

```
cluster-services/
├── monitoring/
│   ├── kustomization.yaml          # Helm 차트 3개 배포
│   ├── signoz-values.yaml          # SigNoz (메트릭+트레이스+로그)
│   ├── otel-collector-values.yaml  # OpenTelemetry Collector
│   ├── k8s-infra-values.yaml       # k8s 인프라 에이전트 (DaemonSet)
│   └── namespace.yaml
├── service-mesh/
│   ├── kustomization.yaml          # Istio 배포
│   ├── istio-values.yaml           # Istio Helm values
│   ├── gateway.yaml                # Gateway + AuthorizationPolicy
│   ├── telemetry.yaml              # Istio 텔레메트리
│   └── namespace.yaml
└── logging/
    ├── kustomization.yaml
    └── namespace.yaml
```

### 옵저버빌리티 스택 이해

이 프로젝트는 **SigNoz 기반 통합 스택**을 선택했습니다:

```
기존 스택:                    현재 스택:
Prometheus (메트릭)     →     SigNoz (메트릭+트레이스+로그 통합)
Grafana (대시보드)      →       └── ClickHouse 백엔드
Jaeger (트레이스)       →     OTEL Collector (데이터 수집 게이트웨이)
ELK (로그)             →     k8s-infra (DaemonSet, 노드 메트릭/로그)
```

---

## HIGH-01: OTEL Collector 이중 배포

**파일**: `cluster-services/monitoring/kustomization.yaml`

### 현재 구성

```yaml
helmCharts:
  # 1) SigNoz 차트 (내장 OTEL Collector 포함)
  - name: signoz
    repo: https://registry.example.com/chartrepo/signoz
    version: "0.110.1"
    valuesFile: signoz-values.yaml

  # 2) 독립 OTEL Collector (별도 배포)
  - name: opentelemetry-collector
    repo: https://registry.example.com/chartrepo/opentelemetry
    version: "0.108.0"
    valuesFile: otel-collector-values.yaml
```

그리고 `signoz-values.yaml:147`:
```yaml
otelCollector:
  enabled: true   # SigNoz 내장 OTEL Collector 활성화
```

### 문제점

**OTEL Collector가 2개** 실행됩니다:

```
앱 Pod → [독립 OTEL Collector] → SigNoz ClickHouse
앱 Pod → [SigNoz 내장 OTEL Collector] → SigNoz ClickHouse
```

- 리소스 낭비 (CPU/Memory 2배)
- 데이터 중복 인제스천 가능성
- 설정 동기화 문제 (어느 Collector를 사용해야 하는지 혼란)

### 학습: OTEL Collector 아키텍처

```
[앱] --OTLP--> [OTEL Collector Gateway] ---> [SigNoz/백엔드]
                    ↑
                수집+변환+라우팅 역할
```

OTEL Collector는 **데이터 파이프라인 게이트웨이** 역할입니다. 하나만 있으면 충분합니다.

### 수정 방향

둘 중 하나를 선택:
- **방법 A**: SigNoz 내장 Collector 비활성화, 독립 Collector만 사용
  ```yaml
  # signoz-values.yaml
  otelCollector:
    enabled: false
  ```
- **방법 B**: 독립 Collector 제거, SigNoz 내장 Collector만 사용
  → kustomization.yaml에서 opentelemetry-collector 차트 제거

---

## HIGH-02: Istio mTLS가 PERMISSIVE 모드

**파일**: `cluster-services/service-mesh/gateway.yaml:126-139`

### 현재 코드

```yaml
apiVersion: security.istio.io/v1
kind: PeerAuthentication
metadata:
  name: default-mtls
  namespace: istio-system
spec:
  mtls:
    mode: PERMISSIVE   # 평문 + mTLS 모두 허용
```

### 문제점

| 모드 | 평문 트래픽 | mTLS 트래픽 |
|------|------------|------------|
| **PERMISSIVE** | 허용 | 허용 |
| **STRICT** | 차단 | 허용 |

PERMISSIVE에서는 암호화되지 않은 트래픽이 허용되어 **서비스 간 통신이 도청 가능**합니다.

주석에 "마이그레이션 완료 후 STRICT로 전환"이라 되어 있지만:
- 마이그레이션 완료 기준이 없음
- 전환 일정이 없음
- 현재 평문 트래픽을 모니터링하는 방법이 없음

### 학습: Istio mTLS 마이그레이션 절차

```
1. PERMISSIVE 모드 설정 (현재)
2. 텔레메트리로 평문 트래픽 비율 모니터링
   → istio_requests_total{connection_security_policy="none"}
3. 평문 트래픽이 0%가 되면 STRICT로 전환
4. 특정 네임스페이스에서 먼저 STRICT 적용 후 확장
```

주목할 점: `gateway.yaml:142-167`에서 monitoring, logging 네임스페이스는 이미 **STRICT**로 설정되어 있습니다. 이는 좋은 접근입니다.

---

## HIGH-03: SigNoz OIDC Secret 생성 메커니즘 부재

**파일**: `cluster-services/monitoring/signoz-values.yaml:109-128`

### 현재 코드

```yaml
extraEnv:
  - name: SIGNOZ_AUTH_OIDC_ENABLED
    value: "true"
  - name: SIGNOZ_OIDC_ISSUER_URL
    value: "https://service.example.internal/realms/scp"
  - name: SIGNOZ_OIDC_CLIENT_ID
    valueFrom:
      secretKeyRef:
        name: signoz-oidc-secret    # ← 이 Secret은 어디서 생성?
        key: client-id
  - name: SIGNOZ_OIDC_CLIENT_SECRET
    valueFrom:
      secretKeyRef:
        name: signoz-oidc-secret
        key: client-secret
```

### 문제점

`signoz-oidc-secret` Secret을 참조하지만:

1. kustomization.yaml에 Secret 생성 리소스가 없음
2. ExternalSecret 정의도 없음
3. 수동 생성 절차도 문서화되지 않음

OIDC 인증이 실패하면 SigNoz UI가 **인증 없이 노출**되거나, Pod가 시작 실패할 수 있습니다.

### 학습: Kubernetes에서 Secret 참조 실패 시

```yaml
valueFrom:
  secretKeyRef:
    name: signoz-oidc-secret
    key: client-id
    # optional: true 가 없으면 → Pod 시작 실패 (CrashLoopBackOff)
    # optional: true 가 있으면 → 환경변수가 빈 값으로 설정
```

현재 코드에 `optional: true`가 없으므로, Secret이 없으면 **SigNoz Pod가 시작되지 않습니다**.

---

## MEDIUM-01: 네임스페이스에 Pod Security Standards 미적용

**파일**: `cluster-services/monitoring/namespace.yaml`, `logging/namespace.yaml`, `service-mesh/namespace.yaml`

### 현재 코드

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: monitoring
  labels:
    team: platform
    managed-by: gitops
    scp.skcc.com/managed-by: gitops
    istio-injection: enabled
    # pod-security.kubernetes.io 레이블 없음!
```

### 문제점

Kubernetes 1.25+의 **Pod Security Admission (PSA)**은 네임스페이스 레이블로 보안 수준을 강제합니다. 현재 이 레이블이 없어서 네임스페이스 수준의 보안 강제가 없습니다.

### 학습: Pod Security Standards (PSS)

```yaml
metadata:
  labels:
    # 위반 시 Pod 생성 차단
    pod-security.kubernetes.io/enforce: restricted
    # 위반 시 감사 로그에 기록
    pod-security.kubernetes.io/audit: restricted
    # 위반 시 사용자에게 경고
    pod-security.kubernetes.io/warn: restricted
```

3단계 보안 수준:
| 레벨 | 설명 |
|------|------|
| **privileged** | 제한 없음 |
| **baseline** | 알려진 위험 설정 차단 (hostNetwork, privileged 등) |
| **restricted** | 최소 권한 원칙 (runAsNonRoot, drop ALL 등) |

Helm 차트로 배포되는 워크로드는 values에서 SecurityContext를 설정하지만, 다른 경로로 배포되는 Pod에는 적용되지 않습니다.

---

## MEDIUM-02: ClickHouse 리소스 제한 사이징 검토

**파일**: `cluster-services/monitoring/signoz-values.yaml:50-72`

### 현재 코드

```yaml
clickhouse:
  resources:
    requests:
      cpu: "1"
      memory: "2Gi"
    limits:
      cpu: "4"
      memory: "8Gi"
  persistence:
    size: 100Gi
    storageClass: "scp-block-storage"
```

### 검토 포인트

ClickHouse는 SigNoz의 **데이터 백엔드**로, 메트릭/트레이스/로그를 모두 저장합니다. 100Gi 볼륨이 운영 환경에서 충분한지 계산이 필요합니다:

- 일반적인 메트릭 데이터: ~1GB/일 (중규모 클러스터)
- 트레이스 데이터: ~5-10GB/일 (샘플링 비율에 따라)
- 로그 데이터: ~10-50GB/일 (로그 레벨에 따라)

보존 기간(retention)이 7일이라면 최소 ~100-400GB가 필요할 수 있습니다.

---

## MEDIUM-03: 모니터링 수집기의 로그 파일 수집 권한

**파일**: `cluster-services/monitoring/k8s-infra-values.yaml:82-117`

### 현재 코드

```yaml
securityContext:
  runAsNonRoot: true
  readOnlyRootFilesystem: true
  allowPrivilegeEscalation: false

extraVolumes:
  - name: tmpdir
    emptyDir: {}
extraVolumeMounts:
  - name: tmpdir
    mountPath: /tmp
```

### 검토 포인트

k8s-infra는 **DaemonSet**으로 노드의 로그를 수집합니다. `readOnlyRootFilesystem: true`가 설정되어 있는데, 로그 수집기가 중간 처리 파일을 쓸 수 있는 공간이 `/tmp`뿐입니다.

filelog receiver가 체크포인트 파일(어디까지 읽었는지)을 저장하려면 추가 emptyDir 볼륨이 필요할 수 있습니다.

---

## SecurityContext 준수 현황

모든 Helm values에서 SecurityContext가 올바르게 설정되어 있습니다:

| 서비스 | runAsNonRoot | readOnlyRootFilesystem | allowPrivilegeEscalation | capabilities.drop |
|--------|:---:|:---:|:---:|:---:|
| SigNoz | O | O | O | [ALL] |
| OTEL Collector | O | O | O | [ALL] |
| k8s-infra | O | O | O | [ALL] |
| Istio (istiod) | O | O | O | [ALL] |

이미지 출처도 모두 `registry.example.com`을 사용하고 있습니다:

| 서비스 | 이미지 |
|--------|--------|
| ClickHouse | `registry.example.com/clickhouse/clickhouse-server:25.5.6` |
| SigNoz | `registry.example.com/signoz/signoz:v0.110.1` |
| OTEL Collector | `registry.example.com/otel/opentelemetry-collector-contrib:0.115.0` |
| Istio | `registry.example.com/istio:1.29.0` |

---

## 다음 단계

- [04-policy-as-code.md](./04-policy-as-code.md) — OPA/Kyverno 정책 로직 오류
