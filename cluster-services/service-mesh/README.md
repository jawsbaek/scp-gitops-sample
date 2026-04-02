# service-mesh (Istio)

## 목적 및 역할

Istio 서비스 메시는 SCP SKE 클러스터의 서비스 간 통신 보안(mTLS), 트래픽 관리(인그레스 게이트웨이), 분산 트레이싱(SigNoz OTLP 연동)을 담당합니다.
모든 네임스페이스 간 트래픽은 Zero-Trust 원칙에 따라 기본 거부 후 명시적 허용 정책을 적용합니다.

```
인터넷 / 내부망
      │
      ▼
Istio Ingress Gateway  (*.service.example.internal, *service.example.internal)
      │  HTTPS/TLS (cert-manager 인증서)
      ├─▶ ArgoCD UI       (argocd.example.com)
      └─▶ SigNoz UI       (signoz.service.example.internal)

앱 네임스페이스 간 통신
  Envoy Sidecar ──mTLS──▶ Envoy Sidecar
  (PERMISSIVE → 점진적 STRICT 전환)

분산 트레이싱
  Envoy ──OTLP gRPC──▶ signoz-otel-collector.monitoring:4317
```

## 파일 설명

| 파일 | 설명 |
|------|------|
| `namespace.yaml` | `istio-system` 네임스페이스 정의 |
| `kustomization.yaml` | Istio Helm 차트 3종(base, istiod, gateway) + 리소스 묶음 |
| `istio-values.yaml` | Istiod Helm Values: 이미지(`registry.example.com/istio:1.29.0`), HA 설정(2~5 레플리카), SigNoz OTLP 확장 프로바이더 |
| `gateway.yaml` | 메인 인그레스 게이트웨이, 내부 mTLS 게이트웨이, ArgoCD/SigNoz VirtualService, PeerAuthentication, AuthorizationPolicy |
| `telemetry.yaml` | Istio Telemetry API v1: SigNoz OTLP 트레이싱(샘플링 10%), 액세스 로그 설정 |
| `peer-authentication.yaml` | Ambient Mesh 모드 AuthorizationPolicy (istio-system 내 통신 허용) |
| `authorization-policies/allow-ingress.yaml` | 인그레스 게이트웨이 → 앱 네임스페이스 트래픽 허용 |
| `authorization-policies/allow-monitoring.yaml` | 모니터링 네임스페이스 접근 허용 |
| `authorization-policies/deny-all.yaml` | 기본 전체 거부 (Zero-Trust) |

## Helm 차트 구성 (v1.29.0)

| 차트 | 릴리즈명 | 역할 |
|------|---------|------|
| `base` | `istio-base` | CRD 설치 |
| `istiod` | `istiod` | 컨트롤 플레인 (Pilot, CA) |
| `gateway` | `istio-ingressgateway` | 인그레스 게이트웨이 데이터 플레인 |

모든 이미지는 `registry.example.com/istio` 레지스트리에서 가져옵니다.

## 환경별 차이점

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| Istiod 레플리카 | 2 | 2 | 2~5 (HPA) |
| mTLS 모드 | PERMISSIVE | PERMISSIVE | PERMISSIVE → STRICT 전환 예정 |
| 트레이싱 샘플링 | 10% | 10% | 1% (권장, telemetry.yaml 오버라이드) |
| 트레이싱 백엔드 | SigNoz OTLP | SigNoz OTLP | SigNoz OTLP |

## SigNoz OTLP 연동 설정

`istio-values.yaml`의 `meshConfig.extensionProviders`에서 SigNoz OTel Collector 엔드포인트를 지정합니다:

```yaml
extensionProviders:
  - name: otel-tracing
    opentelemetry:
      port: 4317
      service: signoz-otel-collector.monitoring.svc.cluster.local
  - name: otel-accesslog
    envoyOtelAls:
      service: signoz-otel-collector.monitoring.svc.cluster.local
      port: 4317
```

`telemetry.yaml`의 `Telemetry` CR에서 샘플링 비율과 커스텀 태그(cluster_name, environment, region)를 설정합니다.

## 연동 컴포넌트

- **cert-manager** (`cluster-services/cert-manager/`): 인그레스 게이트웨이 TLS 인증서(`scp-main-tls-secret`) 발급
- **monitoring/signoz** (`cluster-services/monitoring/signoz/`): OTLP 트레이스/액세스 로그 수신 대상
- **network-policies** (`cluster-services/network-policies/`): `allow-istio-control.yaml`로 컨트롤 플레인 통신 허용
- **ArgoCD** (`cluster-services/argocd/`): `argocd-vs` VirtualService로 UI 라우팅

## 헬스 체크 및 검증 명령어

```bash
# Istio 컴포넌트 상태 확인
kubectl get pods -n istio-system

# Istiod 동작 확인
kubectl get deploy istiod -n istio-system

# 인그레스 게이트웨이 외부 IP 확인
kubectl get svc istio-ingressgateway -n istio-system

# 사이드카 주입 확인 (네임스페이스 레이블)
kubectl get ns monitoring -o jsonpath='{.metadata.labels}'

# mTLS 상태 확인
kubectl exec -n istio-system deploy/istiod -- pilot-discovery request GET /debug/config_dump | \
  python3 -c "import sys,json; d=json.load(sys.stdin); print('ok')"

# PeerAuthentication 정책 확인
kubectl get peerauthentication -A

# AuthorizationPolicy 확인
kubectl get authorizationpolicy -A

# 특정 Pod의 사이드카 설정 덤프
kubectl exec -n <네임스페이스> <pod명> -c istio-proxy -- \
  pilot-agent request GET /config_dump

# 트레이스 전송 확인 (SigNoz UI에서 서비스 검색)
# https://signoz.service.example.internal → Traces → 서비스명 검색
```

## 자주 발생하는 문제 해결

### 사이드카가 주입되지 않음

```bash
# 네임스페이스에 istio-injection 레이블 확인
kubectl get ns <네임스페이스> --show-labels

# 레이블 추가 (사이드카 모드)
kubectl label ns <네임스페이스> istio-injection=enabled
```

### 서비스 간 통신이 차단됨 (AuthorizationPolicy)

```bash
# 403 응답 시: AuthorizationPolicy 확인
kubectl get authorizationpolicy -A

# 사이드카 프록시 액세스 로그에서 원인 확인
kubectl logs <pod명> -c istio-proxy -n <네임스페이스> | grep -i denied
```

### 트레이싱이 SigNoz에 나타나지 않음

1. SigNoz OTel Collector가 실행 중인지 확인: `kubectl get pods -n monitoring -l app.kubernetes.io/name=opentelemetry-collector`
2. `telemetry.yaml`의 `randomSamplingPercentage` 값 확인 (prod는 1%로 낮을 수 있음)
3. `network-policies/allow-monitoring.yaml`에서 OTLP 포트(4317, 4318) 허용 여부 확인

### 인그레스 게이트웨이 TLS 오류

```bash
# TLS Secret 존재 여부 확인
kubectl get secret scp-main-tls-secret -n istio-system

# cert-manager Certificate 상태 확인
kubectl get certificate -n istio-system
```
