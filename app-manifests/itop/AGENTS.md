<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# app-manifests/itop/ — iTop IT 운영 관리 포털

IT 서비스 관리(ITSM) 및 구성 관리 데이터베이스(CMDB)를 제공하는 iTop 애플리케이션입니다.

## Purpose

- **ITSM 운영**: 인시던트, 변경, 요청, 자산 관리 통합 플랫폼
- **CMDB**: IT 구성 요소 중앙화 관리
- **커스터마이징 용이**: PHP 기반으로 확장 가능

## Key Files

| 파일 | 설명 |
|------|------|
| `base/deployment.yaml` | iTop PHP 애플리케이션 Pod 스펙 |
| `base/service.yaml` | ClusterIP 서비스 (포트 80) |
| `base/configmap.yaml` | iTop 설정값 (DB 엔드포인트, 애플리케이션 파라미터) |
| `base/external-secret.yaml` | Vault에서 DB 자격증명 동기화 |
| `base/networkpolicy.yaml` | 네트워크 격리 정책 |
| `base/kustomization.yaml` | Kustomize 리소스 목록 |
| `overlays/dev/kustomization.yaml` | 개발 환경 설정 (레플리카 1) |

## For AI Agents

### Working In This Directory

#### iTop 배포 확인

```bash
# Argo CD에서 iTop Application 상태 확인
argocd app get itop-dev
argocd app get itop-staging (만약 있다면)
argocd app get itop-prod (만약 있다면)

# Pod 상태 확인
kubectl get pods -n itop-dev -l app=itop
kubectl logs -n itop-dev -l app=itop --tail=50

# 서비스 접근
kubectl port-forward -n itop-dev svc/itop 8080:80
# 브라우저: http://localhost:8080
```

#### iTop 설정 수정

```bash
# ConfigMap에서 설정값 수정
kubectl edit cm itop-config -n itop-dev

# 재배포 (Pod 재시작)
kubectl rollout restart deployment/itop -n itop-dev
```

#### DB 자격증명 업데이트

```bash
# ExternalSecret이 Vault에서 자동 동기화
# Vault 경로: secret/data/dev/db/itop (key: password)

# 동기화 상태 확인
kubectl get externalsecret -n itop-dev itop-secrets
kubectl describe externalsecret -n itop-dev itop-secrets
```

### Common Patterns

#### ConfigMap 구조

```yaml
# base/configmap.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: itop-config
data:
  # DB 연결 정보 (ExternalSecret에서 password 주입)
  DB_HOST: "postgresql.databases.svc.cluster.local"
  DB_PORT: "5432"
  DB_NAME: "itop"
  DB_USER: "itop_user"
  
  # iTop 애플리케이션 설정
  APP_LOG_LEVEL: "info"
  APP_DEBUG: "false"
```

#### ExternalSecret 패턴

```yaml
# base/external-secret.yaml
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: itop-secrets
spec:
  refreshInterval: 5m
  secretStoreRef:
    name: cluster-secret-store
    kind: ClusterSecretStore
  target:
    name: itop-secrets
    creationPolicy: Owner
  data:
    - secretKey: db_password
      remoteRef:
        key: secret/data/dev/db/itop
        property: password
```

#### Deployment 헬스 체크

```yaml
# iTop의 Health Check 경로
livenessProbe:
  httpGet:
    path: /            # iTop 메인 페이지
    port: 80
  initialDelaySeconds: 30
  periodSeconds: 20
  failureThreshold: 3

readinessProbe:
  httpGet:
    path: /
    port: 80
  initialDelaySeconds: 10
  periodSeconds: 10
  failureThreshold: 3
```

#### NetworkPolicy (개발)

```yaml
# overlays/dev/networkpolicy.yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: itop
spec:
  podSelector:
    matchLabels:
      app: itop
  policyTypes:
    - Ingress
    - Egress
  ingress:
    # 같은 네임스페이스의 Pod만 접근 가능
    - from:
        - namespaceSelector:
            matchLabels:
              name: itop-dev
  egress:
    # Kubernetes DNS
    - to:
        - podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
    # PostgreSQL (DB)
    - to:
        - podSelector:
            matchLabels:
              app: postgresql
```

## Dependencies

| 컴포넌트 | 용도 |
|----------|------|
| PostgreSQL (또는 CNPG) | 메인 데이터베이스 |
| OpenBao | 자격증명 저장소 |
| External Secrets Operator | DB 자격증명 동기화 |
| Argo CD | 매니페스트 자동 동기화 |

### 환경별 특성

| 항목 | 개발 |
|------|-----|
| 네임스페이스 | itop-dev |
| 레플리카 | 1 |
| 이미지 | harbor.scp.internal/itop/itop:x.y.z-dev.N |
| CPU | req: 50m / limit: 200m |
| Memory | req: 128Mi / limit: 512Mi |
| 노드 풀 | app-pool |

---

**참고**: iTop 초기화 및 설정은 별도 가이드 참조
