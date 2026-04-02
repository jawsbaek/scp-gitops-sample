<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# network-policies

## Purpose

Kubernetes NetworkPolicy를 통해 네임스페이스 간 트래픽을 Zero-Trust 원칙으로 제어합니다.
기본 전체 차단(default-deny-all) 후 명시적으로 필요한 트래픽만 허용합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `default-deny-all.yaml` | 모든 인그레스/이그레스 차단 기본 정책 |
| `allow-dns.yaml` | kube-dns(53) 포트 이그레스 허용 |
| `allow-argocd.yaml` | argocd 네임스페이스 → 앱 배포 허용 |
| `allow-monitoring.yaml` | monitoring → 메트릭 스크레이핑 |
| `allow-istio-control.yaml` | istio-system 컨트롤 플레인 통신 |
| `allow-vault.yaml` | OpenBao API 포트(8200) 이그레스 |
| `allow-cnpg.yaml` | CNPG Operator → PostgreSQL |
| `allow-umami.yaml`, `allow-langraph.yaml`, `allow-itop.yaml` | 각 DB 접근 제어 |
| `kustomization.yaml` | 전체 리소스 묶음 |

## For AI Agents

### Working In This Directory

1. **새 정책 추가**: 새 `allow-{service}.yaml` 파일 생성:
   ```yaml
   apiVersion: networking.k8s.io/v1
   kind: NetworkPolicy
   metadata:
     name: allow-my-service
     namespace: my-namespace
   spec:
     podSelector:
       matchLabels:
         app: my-service
     policyTypes:
       - Ingress
       - Egress
     ingress:
       - from:
           - namespaceSelector:
               matchLabels:
                 name: my-namespace
         ports:
           - protocol: TCP
             port: 8080
   ```

2. **정책 테스트**: 새 정책 적용 후 Pod 간 연결 검증

### Common Patterns

**기본 구조**:
1. default-deny-all로 모든 트래픽 기본 차단
2. 필요한 트래픽만 allow-* 정책으로 명시적 허용

**환경별 적용**:
- dev-apps, staging-apps, prod-apps 네임스페이스에 동일한 정책 구조
- 환경 격리는 네임스페이스 분리로 달성

**Istio와의 관계**:
- NetworkPolicy (L3/L4): IP/포트 기반 제어
- Istio AuthorizationPolicy (L7): mTLS, HTTP 메서드/경로 기반 제어
- 두 레이어 모두 통과해야 트래픽 허용

## Dependencies

### Internal

- **namespaces**: dev-apps, staging-apps, prod-apps, monitoring 네임스페이스 사전 생성
- **service-mesh**: Istio AuthorizationPolicy와 함께 작동
- **coredns**: DNS 쿼리 트래픽 (allow-dns.yaml)

### External

- 없음

## Service Integration Points

**트래픽 흐름**:
1. NetworkPolicy (L3/L4) 통과
2. Istio AuthorizationPolicy (L7) 통과
3. 애플리케이션 Pod 도달

## Common Issues & Solutions

**서비스 간 통신 갑자기 차단**
```bash
# NetworkPolicy 확인
kubectl get networkpolicy -n {ns}
kubectl describe networkpolicy {name} -n {ns}

# Istio 사이드카 액세스 로그 확인
kubectl logs {pod} -c istio-proxy -n {ns} | grep -i "denied\|block"
```

**DNS 해석 실패**
```bash
# allow-dns NetworkPolicy 확인
kubectl get networkpolicy allow-dns -n {ns}
# 없으면 kustomization.yaml에 allow-dns.yaml 추가
```

**ArgoCD 배포 후 앱 시작 안 됨**
```bash
# ArgoCD 네임스페이스에서 앱 네임스페이스로의 트래픽 확인
kubectl describe networkpolicy allow-argocd -n {앱 ns}
kubectl get ns argocd --show-labels
```

**DNS 쿼리 지연**
- allow-dns.yaml의 캐시 설정 확인
- kube-dns 서비스 상태 확인
