<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# service-mesh

## Purpose

Istio 서비스 메시는 SCP SKE 클러스터의 서비스 간 통신 보안(mTLS), 트래픽 관리, 분산 트레이싱을 담당합니다.
모든 네임스페이스 간 트래픽은 Zero-Trust 원칙에 따라 기본 거부 후 명시적 허용 정책을 적용합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `namespace.yaml` | istio-system 네임스페이스 |
| `kustomization.yaml` | Istio Helm 차트 3종 (base, istiod, gateway) |
| `istio-values.yaml` | Istiod Helm Values (이미지, HA, OTLP 확장 프로바이더) |
| `gateway.yaml` | 메인 인그레스 게이트웨이, VirtualService, PeerAuthentication, AuthorizationPolicy |
| `telemetry.yaml` | Istio Telemetry API: SigNoz OTLP 트레이싱, 액세스 로그 |
| `peer-authentication.yaml` | mTLS 모드 및 Ambient Mesh 설정 |
| `README.md` | 환경별 설정, SigNoz 연동, 트러블슈팅 |

## For AI Agents

### Working In This Directory

1. **Helm Values 조정**: `istio-values.yaml`에서:
   - Istiod 레플리카 수 (dev: 2, prod: HPA)
   - SigNoz OTLP Collector 엔드포인트
   - 트레이싱 샘플링 비율 (dev: 10%, prod: 1%)

2. **인그레스 게이트웨이 구성**: `gateway.yaml`에서:
   - VirtualService 추가 (새 서비스 라우팅)
   - AuthorizationPolicy 정책 추가
   - TLS 인증서 지정

3. **AuthorizationPolicy 추가**: 네임스페이스별 접근 제어:
   ```yaml
   apiVersion: security.istio.io/v1beta1
   kind: AuthorizationPolicy
   metadata:
     name: allow-my-service
     namespace: my-namespace
   spec:
     rules:
       - from:
           - source:
               namespaces: ["my-namespace"]
         to:
           - operation:
               methods: ["GET", "POST"]
   ```

### Common Patterns

**Helm 차트 구성**:
- `istio-base` — CRD 설치
- `istiod` — 컨트롤 플레인
- `istio-ingressgateway` — 데이터 플레인

**mTLS 모드**:
- PERMISSIVE (현재) — mTLS 선택적
- STRICT (전환 예정) — mTLS 필수

**SigNoz OTLP 연동**:
- 트레이싱: `signoz-otel-collector.monitoring:4317`
- 액세스 로그: 동일 엔드포인트

## Dependencies

### Internal

- **cert-manager**: 인그레스 게이트웨이 TLS 인증서
- **monitoring/signoz**: OTLP 트레이싱 백엔드
- **network-policies**: `allow-istio-control.yaml` (컨트롤 플레인 통신)
- **argocd**: ArgoCD VirtualService 라우팅

### External

- **SCP SKE**: 클러스터 네트워크 인프라

## Service Integration Points

**인그레스 게이트웨이**:
- *.mgmt.scp.internal (ArgoCD, SigNoz)
- *.scp.internal (기타 서비스)

**sidecar 주입**:
- `istio-injection: enabled` 레이블 네임스페이스

**분산 트레이싱**:
- Envoy가 OTLP로 트레이스 전송
- SigNoz에서 수집

## Common Issues & Solutions

**사이드카 주입 안 됨**
```bash
# 네임스페이스 레이블 확인
kubectl get ns {ns} --show-labels

# 레이블 추가
kubectl label ns {ns} istio-injection=enabled
```

**서비스 간 통신 차단**
```bash
# AuthorizationPolicy 확인
kubectl get authorizationpolicy -A

# 사이드카 프록시 로그 확인
kubectl logs {pod} -c istio-proxy -n {ns} | grep -i denied
```

**트레이싱 SigNoz 미나타남**
```bash
# OTel Collector 상태 확인
kubectl get pods -n monitoring -l app.kubernetes.io/name=opentelemetry-collector

# telemetry.yaml 샘플링 비율 확인
kubectl get telemetry -A

# NetworkPolicy에서 OTLP 포트(4317, 4318) 허용 확인
kubectl describe networkpolicy allow-monitoring -n {ns}
```

**인그레스 게이트웨이 TLS 오류**
```bash
# TLS Secret 존재 여부 확인
kubectl get secret scp-main-tls-secret -n istio-system

# cert-manager Certificate 상태 확인
kubectl get certificate -n istio-system
```
