# network-policies

## 목적 및 역할

Kubernetes NetworkPolicy를 통해 네임스페이스 간 트래픽을 Zero-Trust 원칙으로 제어합니다.
기본 전체 차단(default-deny-all) 후 명시적으로 필요한 트래픽만 허용하는 방식을 사용합니다.

```
기본 정책: 모든 인그레스/이그레스 차단 (default-deny-all)
       │
       ├─▶ allow-dns.yaml         : kube-dns(UDP/TCP 53) 허용
       ├─▶ allow-argocd.yaml      : argocd 네임스페이스 → 앱 네임스페이스 배포 허용
       ├─▶ allow-monitoring.yaml  : monitoring → 메트릭 스크레이핑 허용
       ├─▶ allow-istio-control.yaml : istio-system 컨트롤 플레인 통신 허용
       ├─▶ allow-vault.yaml       : vault 네임스페이스 접근 허용
       ├─▶ allow-cnpg.yaml        : CNPG Operator → DB 클러스터 통신 허용
       ├─▶ allow-umami.yaml       : umami-db 접근 허용
       ├─▶ allow-langraph.yaml    : langraph-agent-db 접근 허용
       └─▶ allow-itop.yaml        : itop-db 접근 허용
```

## 파일 설명

| 파일 | 대상 네임스페이스 | 허용 내용 |
|------|------------------|-----------|
| `default-deny-all.yaml` | dev-apps, staging-apps, prod-apps, monitoring | 모든 인그레스/이그레스 차단 (기본값) |
| `allow-dns.yaml` | 전체 | kube-dns UDP/TCP 53 포트 이그레스 허용 |
| `allow-argocd.yaml` | dev-apps, staging-apps, prod-apps | `argocd` 네임스페이스에서 인그레스 허용 |
| `allow-monitoring.yaml` | 전체 | `monitoring` 네임스페이스에서 메트릭 포트 스크레이핑 허용 |
| `allow-istio-control.yaml` | 전체 | `istio-system` 사이드카 주입·헬스체크 통신 허용 |
| `allow-vault.yaml` | external-secrets, 앱 네임스페이스 | OpenBao API 포트(8200) 이그레스 허용 |
| `allow-cnpg.yaml` | cnpg-system | CNPG Operator → PostgreSQL 클러스터 통신 허용 |
| `allow-umami.yaml` | umami 앱 네임스페이스 | umami-db PostgreSQL 포트(5432) 허용 |
| `allow-langraph.yaml` | langraph 앱 네임스페이스 | langraph-agent-db PostgreSQL 포트(5432) 허용 |
| `allow-itop.yaml` | itop 앱 네임스페이스 | itop-db MariaDB 포트(3306) 허용 |
| `kustomization.yaml` | — | 전체 리소스 묶음 |

## 환경별 차이점

NetworkPolicy는 환경별 네임스페이스(`dev-apps`, `staging-apps`, `prod-apps`)에 동일한 정책 구조로 적용됩니다.
환경 격리는 네임스페이스 분리로 달성됩니다.

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| 기본 정책 | deny-all | deny-all | deny-all |
| Istio mTLS 보완 | NetworkPolicy 병행 | NetworkPolicy 병행 | NetworkPolicy 병행 |
| 추가 제한 | 없음 | 없음 | prod-apps 이그레스 엄격 제한 |

## Istio와의 관계

NetworkPolicy(L3/L4)와 Istio AuthorizationPolicy(L7)는 **함께** 적용됩니다.
두 레이어 모두 통과해야 트래픽이 허용됩니다:

```
외부 트래픽
    │
    ▼
NetworkPolicy (L3/L4: IP/포트 기반)    ← 이 디렉토리
    │ 통과
    ▼
Istio AuthorizationPolicy (L7: mTLS, HTTP 메서드/경로 기반)
    │ 통과
    ▼
애플리케이션 Pod
```

## 헬스 체크 및 검증 명령어

```bash
# NetworkPolicy 목록 확인
kubectl get networkpolicy -A

# 특정 네임스페이스 정책 확인
kubectl get networkpolicy -n prod-apps
kubectl describe networkpolicy -n prod-apps

# NetworkPolicy 적용 후 연결 테스트
kubectl run net-test --rm -it --image=registry.example.com/curlimages/curl:latest \
  --restart=Never -n dev-apps -- curl -s http://umami-db.dev-apps:5432

# DNS 해석 테스트
kubectl run dns-test --rm -it --image=registry.example.com/curlimages/curl:latest \
  --restart=Never -n dev-apps -- nslookup kubernetes.default.svc.cluster.local
```

## 자주 발생하는 문제 해결

### 서비스 간 통신이 갑자기 차단됨

```bash
# NetworkPolicy 확인 (deny-all이 적용된 네임스페이스)
kubectl get networkpolicy -n <네임스페이스>

# 해당 서비스에 대한 allow 정책이 있는지 확인
kubectl describe networkpolicy -n <네임스페이스>

# Istio 사이드카 액세스 로그에서 차단 기록 확인
kubectl logs <pod명> -c istio-proxy -n <네임스페이스> | grep -i "denied\|block"
```

### DNS 해석 실패

`allow-dns.yaml`이 적용되지 않은 경우입니다:

```bash
kubectl get networkpolicy allow-dns -n <네임스페이스>
# 없으면: kustomization.yaml에 allow-dns.yaml 추가 후 재적용
```

### ArgoCD 배포 후 앱이 시작되지 않음

ArgoCD 네임스페이스에서 앱 네임스페이스로의 트래픽이 차단된 경우:

```bash
kubectl describe networkpolicy allow-argocd-deploy -n <앱 네임스페이스>
# argocd 네임스페이스 레이블 확인
kubectl get ns argocd --show-labels
```
