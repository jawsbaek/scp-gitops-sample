<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# monitoring

## Purpose

SCP SKE 클러스터의 통합 옵저버빌리티 스택입니다.
SigNoz를 기반으로 메트릭, 트레이스, 로그를 단일 플랫폼에서 수집, 저장, 시각화합니다.
OTel Collector가 OTLP gRPC/HTTP로 텔레메트리를 수신하며, ClickHouse에 저장합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `kustomization.yaml` | 리소스 목록 |
| `namespace.yaml` | monitoring 네임스페이스 |
| `signoz/helm-values.yaml` | SigNoz UI + ClickHouse 공통 설정 |
| `signoz/helm-values-dev.yaml` | dev 환경 오버라이드 |
| `signoz/helm-values-prod.yaml` | prod 환경 오버라이드 |
| `otel-collector-values.yaml` | 독립 OTel Collector (선택 배포) |
| `k8s-infra-values.yaml` | k8s-infra 에이전트 (노드 메트릭) |
| `README.md` | 구성 상세, 애플리케이션 계측 방법 |

## For AI Agents

### Working In This Directory

1. **Helm Values 조정**: 환경별 리소스 및 데이터 보존 기간:
   - dev: 1 ClickHouse 노드, 7일 보존
   - staging: 2 노드, 15일 보존
   - prod: 3 노드, 30일 보존

2. **애플리케이션 계측**: OTLP 엔드포인트 설정:
   ```yaml
   env:
     - name: OTEL_EXPORTER_OTLP_ENDPOINT
       value: "http://otel-collector.monitoring.svc.cluster.local:4317"
     - name: OTEL_SERVICE_NAME
       value: "my-service"
   ```

3. **SigNoz SSO 연동**: 
   - SCP IAM OIDC: `https://iam.scp.internal/realms/scp`
   - SigNoz UI: `https://signoz.mgmt.scp.internal`

### Common Patterns

**컴포넌트 구성**:
- **SigNoz UI**: v0.110.1, 쿼리 엔진 + Alertmanager 통합
- **ClickHouse**: v25.5.6, 200Gi 데이터 볼륨
- **OTel Collector**: v0.129.13, OTLP gRPC/HTTP 게이트웨이

**애플리케이션 계측 언어별 가이드**:
- Java: OpenTelemetry Java Agent 자동 계측
- Python/Node.js: OpenTelemetry SDK 수동 계측

## Dependencies

### Internal

- **service-mesh**: Istio VirtualService로 SigNoz UI 라우팅
- **cert-manager**: SigNoz TLS 인증서
- **network-policies**: `allow-monitoring.yaml` (메트릭 스크레이핑 포트)
- **storage**: ClickHouse PVC (`scp-block-storage-retain`)

### External

- **SCP IAM**: OIDC SSO 인증

## Service Integration Points

**메트릭 수집**:
- OpenBao, CNPG, Istio 등이 Prometheus ServiceMonitor 노출
- SigNoz가 자동 스크레이핑

**트레이싱**:
- Istio Envoy가 OTLP로 트레이스 전송
- 애플리케이션이 OpenTelemetry SDK로 계측

**알림**:
- SigNoz UI에서 규칙 설정
- Slack/이메일 연동 (선택)

## Common Issues & Solutions

**ClickHouse 데이터 저장 실패**
- PVC 상태 확인: `kubectl get pvc -n monitoring`
- ClickHouse Pod 로그: `kubectl logs -n monitoring -l app.kubernetes.io/name=clickhouse`

**OTel Collector 데이터 미수신**
- 앱 OTLP 엔드포인트 설정 확인
- NetworkPolicy에서 monitoring 네임스페이스 접근 허용 확인
- Collector 메트릭: `kubectl port-forward -n monitoring svc/otel-collector 8888:8888`

**SigNoz UI 접근 불가**
- Istio VirtualService 설정 확인
- Istio Ingress Gateway 외부 IP 확인: `kubectl get svc -n istio-system`
- DNS 해석 테스트: `nslookup signoz.mgmt.scp.internal`
