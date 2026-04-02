# monitoring/signoz

## 목적 및 역할

SigNoz는 메트릭·트레이스·로그를 단일 플랫폼에서 통합 관리하는 오픈소스 옵저버빌리티 스택입니다.
SCP GitOps 환경에서는 Grafana + Jaeger + Kibana를 대체하는 통합 모니터링 솔루션으로 채택되었습니다.

```
애플리케이션 / Istio Envoy
    │ OTLP gRPC :4317 / HTTP :4318
    ▼
SigNoz OTel Collector  (registry.example.com/signoz/signoz-otel-collector:v0.129.13)
    │
    ▼
ClickHouse  (registry.example.com/clickhouse/clickhouse-server:25.5.6)
    │  SQL
    ▼
SigNoz UI + Query API  (registry.example.com/signoz/signoz:v0.110.1)
    │ HTTPS / Istio Gateway
    ▼
signoz.service.example.internal
```

## 파일 설명

| 파일 | 설명 |
|------|------|
| `helm-values.yaml` | 공통 기본값: 이미지, ClickHouse(200Gi, 2노드), SigNoz(2레플리카), OTel Collector(2레플리카), SCP IAM OIDC SSO 설정 |
| `helm-values-dev.yaml` | dev 오버라이드: 단일 레플리카, 최소 리소스(ClickHouse 50Gi), Alertmanager 비활성화, LOG_LEVEL=debug |
| `helm-values-prod.yaml` | prod 오버라이드: HA 3노드, 대용량 스토리지(1Ti), HPA 자동 스케일링, PodDisruptionBudget, Alertmanager 활성화 |

## 버전 정보

| 컴포넌트 | 버전 | Harbor 이미지 |
|----------|------|---------------|
| SigNoz (UI+API) | v0.110.1 | `registry.example.com/signoz/signoz:v0.110.1` |
| OTel Collector | v0.129.13 | `registry.example.com/signoz/signoz-otel-collector:v0.129.13` |
| ClickHouse | 25.5.6 | `registry.example.com/clickhouse/clickhouse-server:25.5.6` |
| Helm 차트 | signoz v0.110.1 | `registry.example.com/chartrepo/signoz` |

## 환경별 차이점

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| ClickHouse 노드 수 | 1 | 2 | 3 (HA) |
| ClickHouse 스토리지 | 50Gi | 200Gi | 1Ti |
| SigNoz 레플리카 | 1 | 2 | 3 (HPA: 2~5) |
| OTel Collector 레플리카 | 1 | 2 | 2 (HPA: 2~6) |
| 데이터 보존 | 7일 | 30일 | 트레이스 90일 / 메트릭 180일 / 로그 90일 |
| Alertmanager | 비활성화 | 비활성화 | 활성화 (SCP 웹훅) |
| PodDisruptionBudget | 없음 | 없음 | 활성화 (minAvailable: 2) |
| LOG_LEVEL | debug | info | warn |
| 네임스페이스 | `signoz-dev` | `signoz-staging` | `signoz-prod` |

## SCP IAM OIDC SSO 설정

모든 환경에서 SCP IAM OIDC를 통한 SSO를 사용합니다:

```yaml
env:
  - name: SIGNOZ_AUTH_OIDC_ENABLED
    value: "true"
  - name: SIGNOZ_OIDC_ISSUER_URL
    value: "https://service.example.internal/realms/scp"
  - name: SIGNOZ_OIDC_CLIENT_ID
    valueFrom:
      secretKeyRef:
        name: signoz-oidc-secret   # ESO로 Vault에서 주입
        key: client-id
```

`signoz-oidc-secret`은 External Secrets Operator가 OpenBao에서 자동 주입합니다.

## 연동 컴포넌트

- **Istio/service-mesh** (`cluster-services/service-mesh/`): Envoy 사이드카 → OTel Collector로 트레이스/액세스 로그 전송. `gateway.yaml`의 `signoz-vs` VirtualService로 UI 라우팅
- **External Secrets** (`cluster-services/secrets/`): OIDC 자격증명(`signoz-oidc-secret`)을 OpenBao에서 자동 주입
- **network-policies** (`cluster-services/network-policies/`): `allow-monitoring.yaml`로 OTLP 포트(4317, 4318) 수신 허용
- **Argo Rollouts** (`cluster-services/argo-rollouts/`): AnalysisTemplate에서 SigNoz 메트릭으로 카나리 배포 자동 검증
- **storage** (`cluster-services/storage/`): ClickHouse 데이터 영구 저장에 `scp-block-storage-retain` StorageClass 사용

## 헬스 체크 및 검증 명령어

```bash
# SigNoz 전체 Pod 상태 확인 (네임스페이스는 환경에 따라 조정)
kubectl get pods -n monitoring

# ClickHouse 상태 확인
kubectl get pods -n monitoring -l app.kubernetes.io/name=clickhouse

# OTel Collector 상태 및 수신 포트 확인
kubectl get pods -n monitoring -l app.kubernetes.io/name=opentelemetry-collector
kubectl get svc -n monitoring | grep otel

# SigNoz UI 포트 포워딩 (로컬 접근)
kubectl port-forward -n monitoring svc/signoz-frontend 3301:3301
# 브라우저: http://localhost:3301

# 테스트 트레이스 전송
kubectl run otlp-test --rm -it --image=registry.example.com/curlimages/curl:latest --restart=Never -- \
  curl -X POST http://signoz-otel-collector.monitoring:4318/v1/traces \
  -H 'Content-Type: application/json' -d '{}'

# ClickHouse 스토리지 사용량 확인
kubectl exec -n monitoring -it <clickhouse-pod> -- \
  clickhouse-client --query "SELECT formatReadableSize(sum(bytes_on_disk)) FROM system.parts"

# Alertmanager 상태 (prod)
kubectl get pods -n monitoring -l app.kubernetes.io/name=alertmanager
```

## 자주 발생하는 문제 해결

### SigNoz UI 접근 불가

```bash
# Pod 상태 확인
kubectl get pods -n monitoring -l app.kubernetes.io/name=signoz
kubectl logs -n monitoring -l app.kubernetes.io/name=signoz --tail=50

# Istio VirtualService 확인
kubectl get virtualservice signoz-vs -n monitoring
```

### 트레이스/메트릭이 수집되지 않음

```bash
# OTel Collector 로그에서 수신 오류 확인
kubectl logs -n monitoring -l app.kubernetes.io/name=opentelemetry-collector --tail=100

# NetworkPolicy로 인한 차단 여부 확인
kubectl get networkpolicy -n monitoring
```

### ClickHouse 디스크 부족

```bash
# 현재 사용량 확인
kubectl exec -n monitoring <clickhouse-pod> -- \
  clickhouse-client --query "SELECT table, formatReadableSize(sum(bytes_on_disk)) as size FROM system.parts GROUP BY table ORDER BY sum(bytes_on_disk) DESC"

# PVC 확장 (bs-sc StorageClass는 VolumeExpansion 지원)
kubectl patch pvc <pvc명> -n monitoring -p '{"spec":{"resources":{"requests":{"storage":"500Gi"}}}}'
```

### OIDC 로그인 실패

```bash
# signoz-oidc-secret 존재 여부 확인
kubectl get secret signoz-oidc-secret -n monitoring

# ESO ExternalSecret 동기화 상태 확인
kubectl get externalsecret -n monitoring
```
