<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# app-manifests/langraph-agent/ — LangGraph AI 에이전트 플랫폼

LangGraph 기반 AI 에이전트 플랫폼으로 FastAPI 서버, 백그라운드 워커, 스케줄러로 구성됩니다.

## Purpose

- **AI 에이전트 운영**: LangGraph 기반 자동화 워크플로우
- **확장성**: FastAPI + Worker 아키텍처로 수평 확장 가능
- **모니터링**: OTEL 트레이싱, Prometheus 메트릭 내장

## Key Files

| 파일 | 설명 |
|------|------|
| `base/deployment-api.yaml` | FastAPI 서버 (API 요청 처리) |
| `base/deployment-worker.yaml` | 백그라운드 워커 (비동기 작업) |
| `base/service.yaml` | ClusterIP 서비스 (포트 8000) |
| `base/serviceaccount.yaml` | K8s ServiceAccount |
| `base/configmap.yaml` | 애플리케이션 설정 (OTEL, DB 엔드포인트) |
| `base/cronjob-scheduler.yaml` | 주기적 태스크 트리거 (15분) |
| `base/external-secret.yaml` | LLM API 키, DB 자격증명 (Vault 연동) |
| `base/networkpolicy.yaml` | 네트워크 정책 |
| `base/kustomization.yaml` | Kustomize 리소스 목록 |
| `overlays/dev/kustomization.yaml` | 개발 환경 설정 |

## For AI Agents

### Working In This Directory

#### 배포 상태 확인

```bash
# Argo CD 앱 상태
argocd app get langraph-agent-dev

# Pod 상태 (API, Worker, CronJob)
kubectl get pods -n langraph-agent-dev
kubectl get cronjob -n langraph-agent-dev

# API 서버 로그
kubectl logs -n langraph-agent-dev -l app=langraph-agent-api --tail=100

# 워커 로그
kubectl logs -n langraph-agent-dev -l app=langraph-agent-worker --tail=100

# CronJob 실행 히스토리
kubectl get jobs -n langraph-agent-dev
```

#### API 접근

```bash
# 포트 포워딩
kubectl port-forward -n langraph-agent-dev svc/langraph-agent 8000:8000

# API 확인
curl http://localhost:8000/health
curl http://localhost:8000/docs   # Swagger UI
```

#### 설정 업데이트

```bash
# OTEL, DB 엔드포인트 설정
kubectl edit cm langraph-agent-config -n langraph-agent-dev

# 환경변수 확인
kubectl describe pod -n langraph-agent-dev <pod-name> | grep -A 20 "Environment:"
```

### Common Patterns

#### ConfigMap (애플리케이션 설정)

```yaml
# base/configmap.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: langraph-agent-config
data:
  # OTEL 트레이싱
  OTEL_EXPORTER_OTLP_ENDPOINT: "http://signoz-collector.monitoring.svc.cluster.local:4317"
  OTEL_SERVICE_NAME: "langraph-agent"
  
  # 데이터베이스
  DB_HOST: "postgresql.databases.svc.cluster.local"
  DB_PORT: "5432"
  DB_NAME: "langraph_agent"
  
  # 로그 레벨
  LOG_LEVEL: "info"
```

#### ExternalSecret (민감정보)

```yaml
# base/external-secret.yaml
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: langraph-agent-secrets
spec:
  refreshInterval: 5m
  secretStoreRef:
    name: cluster-secret-store
    kind: ClusterSecretStore
  target:
    name: langraph-agent-secrets
    creationPolicy: Owner
  data:
    # DB 자격증명
    - secretKey: db_password
      remoteRef:
        key: secret/data/dev/db/langraph-agent
        property: password
    # LLM API 키 (OpenAI, Claude 등)
    - secretKey: openai_api_key
      remoteRef:
        key: secret/data/dev/app/langraph-agent
        property: openai_api_key
    - secretKey: claude_api_key
      remoteRef:
        key: secret/data/dev/app/langraph-agent
        property: claude_api_key
```

#### FastAPI Deployment

```yaml
# base/deployment-api.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: langraph-agent-api
spec:
  replicas: 1  # dev; overlay에서 증대
  template:
    spec:
      serviceAccountName: langraph-agent
      containers:
        - name: api
          image: harbor.scp.internal/langraph/agent:1.0.0
          ports:
            - name: http
              containerPort: 8000
          env:
            - name: OTEL_EXPORTER_OTLP_ENDPOINT
              valueFrom:
                configMapKeyRef:
                  name: langraph-agent-config
                  key: OTEL_EXPORTER_OTLP_ENDPOINT
            - name: DB_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: langraph-agent-secrets
                  key: db_password
            - name: OPENAI_API_KEY
              valueFrom:
                secretKeyRef:
                  name: langraph-agent-secrets
                  key: openai_api_key
          livenessProbe:
            httpGet:
              path: /health
              port: 8000
            initialDelaySeconds: 20
            periodSeconds: 20
```

#### Worker Deployment

```yaml
# base/deployment-worker.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: langraph-agent-worker
spec:
  replicas: 1  # dev; overlay에서 증대
  template:
    spec:
      serviceAccountName: langraph-agent
      containers:
        - name: worker
          image: harbor.scp.internal/langraph/agent:1.0.0
          command: ["python", "-m", "langraph_agent.worker"]  # Worker 진입점
          env:
            # API와 동일한 환경변수
            - name: WORKER_THREADS
              value: "4"
```

#### CronJob 스케줄러

```yaml
# base/cronjob-scheduler.yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: langraph-agent-scheduler
spec:
  schedule: "*/15 * * * *"  # 15분마다
  jobTemplate:
    spec:
      template:
        spec:
          serviceAccountName: langraph-agent
          containers:
            - name: scheduler
              image: harbor.scp.internal/langraph/agent:1.0.0
              command: ["python", "-m", "langraph_agent.scheduler"]
              env:
                - name: DB_PASSWORD
                  valueFrom:
                    secretKeyRef:
                      name: langraph-agent-secrets
                      key: db_password
          restartPolicy: OnFailure
      backoffLimit: 3
```

#### ServiceAccount (권한)

```yaml
# base/serviceaccount.yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: langraph-agent
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: langraph-agent
rules:
  # CronJob 생성 권한 (스케줄러가 Job 생성)
  - apiGroups: ["batch"]
    resources: ["jobs"]
    verbs: ["create", "get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: langraph-agent
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: langraph-agent
subjects:
  - kind: ServiceAccount
    name: langraph-agent
```

## Dependencies

| 컴포넌트 | 용도 |
|----------|------|
| PostgreSQL (CNPG) | 메인 데이터베이스 (워크플로우 상태) |
| Redis (또는 RabbitMQ) | 작업 큐 (API → Worker) |
| OpenBao | 자격증명 및 LLM API 키 저장 |
| External Secrets Operator | Vault 동기화 |
| SigNoz | OTEL 트레이싱 수집 |
| Argo CD | 매니페스트 자동 동기화 |

### 환경별 특성

| 항목 | 개발 |
|------|-----|
| 네임스페이스 | langraph-agent-dev |
| API 레플리카 | 1 |
| Worker 레플리카 | 1 |
| 이미지 | harbor.scp.internal/langraph/agent:x.y.z-dev.N |
| CPU (API) | req: 100m / limit: 500m |
| Memory (API) | req: 256Mi / limit: 512Mi |
| 스케줄 | 15분 주기 |
| 노드 풀 | ai-pool (LLM 리소스 사용) |

---

**참고**: LLM API 키는 반드시 Vault에 저장하고 ExternalSecret으로 동기화
