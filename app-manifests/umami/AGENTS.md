<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# app-manifests/umami/ — Umami 웹 분석 플랫폼

프라이버시 중심의 웹 분석 플랫폼으로 Google Analytics 대체용입니다.

## Purpose

- **웹 분석**: 방문자 행동, 페이지 조회, 이벤트 추적
- **프라이버시 보호**: 쿠키 미사용, GDPR 규정 준수
- **경량**: 리소스 효율적인 Node.js 애플리케이션

## Key Files

| 파일 | 설명 |
|------|------|
| `base/deployment.yaml` | Umami Node.js 애플리케이션 |
| `base/service.yaml` | ClusterIP 서비스 (포트 3000) |
| `base/external-secret.yaml` | DB 자격증명 (Vault 연동) |
| `base/networkpolicy.yaml` | 네트워크 정책 |
| `base/kustomization.yaml` | Kustomize 리소스 목록 |
| `overlays/dev/kustomization.yaml` | 개발 환경 설정 |

## For AI Agents

### Working In This Directory

#### 배포 상태 확인

```bash
# Argo CD 앱 상태
argocd app get umami-dev

# Pod 상태
kubectl get pods -n umami-dev -l app=umami
kubectl logs -n umami-dev -l app=umami --tail=50

# 서비스 접근
kubectl port-forward -n umami-dev svc/umami 3000:3000
# 브라우저: http://localhost:3000
```

#### DB 자격증명 확인

```bash
# ExternalSecret 동기화 상태
kubectl get externalsecret -n umami-dev umami-secrets
kubectl describe externalsecret -n umami-dev umami-secrets

# 생성된 Secret 확인 (민감정보는 보이지 않음)
kubectl get secret -n umami-dev umami-secrets
```

### Common Patterns

#### Deployment 구조

```yaml
# base/deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: umami
spec:
  replicas: 1  # dev; overlay에서 증대
  template:
    spec:
      containers:
        - name: umami
          image: harbor.scp.internal/umami/umami:3.0.0
          ports:
            - name: http
              containerPort: 3000
          env:
            # DATABASE_URL는 Secret으로부터 주입
            - name: DATABASE_URL
              valueFrom:
                secretKeyRef:
                  name: umami-secrets
                  key: database_url
            # 기타 설정
            - name: HOSTNAME
              value: "0.0.0.0"
            - name: PORT
              value: "3000"
          
          livenessProbe:
            httpGet:
              path: /api/health
              port: 3000
            initialDelaySeconds: 15
            periodSeconds: 20
          
          readinessProbe:
            httpGet:
              path: /api/health
              port: 3000
            initialDelaySeconds: 5
            periodSeconds: 10
          
          resources:
            requests:
              cpu: "50m"
              memory: "128Mi"
            limits:
              cpu: "200m"
              memory: "256Mi"
```

#### ExternalSecret 패턴

```yaml
# base/external-secret.yaml
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: umami-secrets
spec:
  refreshInterval: 5m
  secretStoreRef:
    name: cluster-secret-store
    kind: ClusterSecretStore
  target:
    name: umami-secrets
    creationPolicy: Owner
  data:
    # Umami는 DATABASE_URL을 직접 사용
    - secretKey: database_url
      remoteRef:
        key: secret/data/dev/db/umami
        property: database_url
```

#### Service 설정

```yaml
# base/service.yaml
apiVersion: v1
kind: Service
metadata:
  name: umami
spec:
  type: ClusterIP
  ports:
    - name: http
      port: 3000
      targetPort: 3000
  selector:
    app: umami
```

#### NetworkPolicy

```yaml
# base/networkpolicy.yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: umami
spec:
  podSelector:
    matchLabels:
      app: umami
  policyTypes:
    - Ingress
    - Egress
  ingress:
    # 같은 네임스페이스의 Pod 접근 허용
    - from:
        - namespaceSelector:
            matchLabels:
              name: umami-dev
  egress:
    # DNS
    - to:
        - podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
    # PostgreSQL 데이터베이스
    - to:
        - podSelector:
            matchLabels:
              app: postgresql
```

#### dev Overlay

```yaml
# overlays/dev/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

bases:
  - ../../base

namespace: umami-dev

commonLabels:
  environment: dev

images:
  - name: harbor.scp.internal/umami/umami
    newTag: "3.0.0-dev.1"

replicas:
  - name: umami
    count: 1
```

## Dependencies

| 컴포넌트 | 용도 |
|----------|------|
| PostgreSQL (CNPG) | 분석 데이터 저장 |
| OpenBao | 자격증명 저장소 |
| External Secrets Operator | DB URL 동기화 |
| Argo CD | 매니페스트 자동 동기화 |

### 환경별 특성

| 항목 | 개발 |
|------|-----|
| 네임스페이스 | umami-dev |
| 레플리카 | 1 |
| 이미지 | harbor.scp.internal/umami/umami:x.y.z-dev.N |
| 포트 | 3000 |
| CPU | req: 50m / limit: 200m |
| Memory | req: 128Mi / limit: 256Mi |
| 노드 풀 | app-pool |

### Umami DATABASE_URL 형식

```
postgresql://username:password@host:port/database
예: postgresql://umami:password@postgresql.databases.svc.cluster.local:5432/umami
```

---

**참고**: Umami 초기 설정(관리자 계정 생성)은 배포 후 별도 수행 필요
