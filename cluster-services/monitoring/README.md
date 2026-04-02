# Monitoring — SigNoz 통합 옵저버빌리티

SCP SKE 클러스터의 통합 옵저버빌리티 스택입니다.
SigNoz를 기반으로 메트릭, 트레이스, 로그를 단일 플랫폼에서 수집·저장·시각화합니다.

## 아키텍처

```mermaid
graph TB
    subgraph "SCP SKE 클러스터 (환경별)"
        subgraph "monitoring 네임스페이스"
            APP["SigNoz UI + Query API<br/>v0.110.1 (2 replicas)"]
            CH["ClickHouse<br/>v25.5.6 (2 nodes)<br/>200Gi PVC"]
            OC["OTel Collector<br/>v0.129.13 (2 replicas)"]
        end
        subgraph "애플리케이션 네임스페이스"
            SVC1["Service A"]
            SVC2["Service B"]
        end
    end
    SVC1 -->|"OTLP gRPC :4317"| OC
    SVC2 -->|"OTLP HTTP :4318"| OC
    OC -->|"traces / metrics / logs"| CH
    APP -->|SQL| CH
    USER(("SCP 사용자")) -->|"HTTPS / Istio"| APP
```

## 디렉토리 구조

```
monitoring/
├── kustomization.yaml          # Kustomize 리소스 목록
├── namespace.yaml              # monitoring 네임스페이스
├── signoz/                     # SigNoz Helm values
│   ├── helm-values.yaml        # 공통 기본값 (dev/staging/prod)
│   ├── helm-values-dev.yaml    # dev 환경 오버라이드 (축소 리소스)
│   └── helm-values-prod.yaml   # prod 환경 오버라이드 (확장 리소스)
├── signoz-values.yaml          # (레거시) 통합 values — signoz/ 디렉토리로 이전됨
├── otel-collector-values.yaml  # 독립 OTel Collector values (선택 배포)
└── k8s-infra-values.yaml       # k8s-infra 에이전트 values (노드 메트릭)
```

## 컴포넌트 상세

### SigNoz (UI + Query API)

SigNoz 0.110.1에서 UI, Query Service, Alertmanager가 단일 컨테이너로 통합되었습니다.

| 항목 | 값 |
|------|-----|
| 이미지 | `registry.example.com/signoz/signoz:v0.110.1` |
| replicas | 2 (prod: 오버라이드) |
| 리소스 요청 | 500m CPU / 1Gi 메모리 |
| 리소스 제한 | 2 CPU / 4Gi 메모리 |
| 알림 규칙 PVC | 10Gi (`scp-block-storage-retain`) |
| SSO | SCP IAM OIDC (`https://service.example.internal/realms/scp`) |
| 접근 URL | `https://signoz.service.example.internal` (Istio VirtualService) |

### ClickHouse (백엔드 스토리지)

SigNoz의 모든 데이터(트레이스, 메트릭, 로그)를 저장하는 컬럼형 데이터베이스입니다.

| 항목 | 값 |
|------|-----|
| 이미지 | `registry.example.com/clickhouse/clickhouse-server:25.5.6` |
| replicas | 2 |
| 리소스 요청 | 1 CPU / 4Gi 메모리 |
| 리소스 제한 | 2 CPU / 8Gi 메모리 |
| PVC | 200Gi (`scp-block-storage-retain`) per node |
| 데이터 보존 | 트레이스 30일, 메트릭 30일, 로그 15일 |

### OTel Collector (OTLP 수신 게이트웨이)

애플리케이션에서 전송하는 OTLP 텔레메트리 데이터를 수신하여 ClickHouse로 라우팅합니다.

| 항목 | 값 |
|------|-----|
| 이미지 | `registry.example.com/signoz/signoz-otel-collector:v0.129.13` |
| replicas | 2 |
| OTLP gRPC 포트 | 4317 |
| OTLP HTTP 포트 | 4318 |
| 리소스 제한 | 1 CPU / 2Gi 메모리 |

## 환경별 설정 차이

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| ClickHouse replicas | 1 | 2 | 3 |
| ClickHouse PVC | 50Gi | 100Gi | 200Gi |
| SigNoz replicas | 1 | 2 | 2+ |
| 데이터 보존 기간 | 7일 | 15일 | 30일 |
| 설정 파일 | `helm-values-dev.yaml` | `helm-values.yaml` | `helm-values-prod.yaml` |

## 애플리케이션 계측 방법

### OTLP 엔드포인트 환경변수 설정

```yaml
# Deployment 또는 Pod spec에 추가
env:
  - name: OTEL_EXPORTER_OTLP_ENDPOINT
    value: "http://otel-collector.monitoring.svc.cluster.local:4317"
  - name: OTEL_SERVICE_NAME
    value: "my-service"
  - name: OTEL_RESOURCE_ATTRIBUTES
    value: "service.namespace=dev,deployment.environment=dev"
```

### OpenTelemetry SDK 자동 계측 (Java 예시)

```yaml
# initContainer로 Java agent 주입
initContainers:
  - name: otel-agent
    image: registry.example.com/open-telemetry/opentelemetry-java-agent:2.x.x
    command: ["cp", "/javaagent.jar", "/otel/javaagent.jar"]
    volumeMounts:
      - name: otel-agent
        mountPath: /otel
env:
  - name: JAVA_TOOL_OPTIONS
    value: "-javaagent:/otel/javaagent.jar"
```

## 헬스 체크

```bash
# SigNoz 파드 상태
kubectl get pods -n monitoring -l app.kubernetes.io/name=signoz

# ClickHouse 파드 상태
kubectl get pods -n monitoring -l app.kubernetes.io/name=clickhouse

# OTel Collector 파드 상태
kubectl get pods -n monitoring -l app.kubernetes.io/name=otel-collector

# SigNoz UI 접근 가능 여부 확인 (클러스터 내부)
kubectl run curl-test --image=registry.example.com/curlimages/curl:latest --rm -it --restart=Never -- \
  curl -s http://signoz.monitoring.svc.cluster.local:3301/api/v1/health

# ClickHouse 접속 테스트
kubectl exec -n monitoring \
  $(kubectl get pod -n monitoring -l app.kubernetes.io/name=clickhouse -o jsonpath='{.items[0].metadata.name}') \
  -- clickhouse-client --query "SELECT version()"

# OTel Collector 메트릭 확인
kubectl port-forward -n monitoring svc/otel-collector 8888:8888
curl localhost:8888/metrics
```

## 알림 설정

SigNoz 내장 Alertmanager를 통해 Slack 알림을 구성합니다.
알림 규칙은 SigNoz UI (`https://signoz.service.example.internal/alerts`)에서 관리합니다.

Argo CD 레벨 알림은 `gitops-control-plane/argocd/argocd-notifications-cm.yaml`에서 설정합니다.

## 보안

- 모든 이미지: `registry.example.com` 전용
- 모든 컨테이너: `runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`
- SSO: SCP IAM OIDC 연동 (직접 계정 생성 불필요)
- Ingress: Istio VirtualService로 트래픽 관리 (`ingress.enabled: false`)
- NetworkPolicy: `cluster-services/network-policies/allow-monitoring.yaml` 참고

## 관련 파일

- `cluster-services/network-policies/allow-monitoring.yaml` — NetworkPolicy
- `cluster-services/service-mesh/authorization-policies/allow-monitoring.yaml` — Istio AuthorizationPolicy
- `cluster-services/openbao/helm-values.yaml` — OpenBao Prometheus ServiceMonitor 설정
- `gitops-control-plane/argocd/argocd-notifications-cm.yaml` — Argo CD Slack 알림
