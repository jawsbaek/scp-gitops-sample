# LangGraph Agent

LangGraph 기반 AI 에이전트 플랫폼입니다.
FastAPI REST API 서버, 백그라운드 워커, 15분 주기 스케줄러로 구성됩니다.

## 역할

- **API 서버 (deployment-api)**: 외부 요청을 받아 에이전트 태스크를 시작하고 상태를 조회하는 FastAPI 서버
- **워커 (deployment-worker)**: 큐에서 태스크를 꺼내 LangGraph 에이전트를 실행하는 백그라운드 프로세스
- **스케줄러 (cronjob-scheduler)**: 15분마다 실행되어 주기적 태스크를 트리거하는 CronJob

## 디렉토리 구조

```
langraph-agent/
├── base/
│   ├── kustomization.yaml       # 리소스 목록·공통 레이블
│   ├── deployment-api.yaml      # FastAPI 서버 (uvicorn, 포트 8000)
│   ├── deployment-worker.yaml   # 백그라운드 워커
│   ├── service.yaml             # API 서버용 ClusterIP 서비스
│   ├── serviceaccount.yaml      # 전용 ServiceAccount
│   ├── configmap.yaml           # OTEL·DB 엔드포인트 등 비밀 아닌 설정
│   ├── cronjob-scheduler.yaml   # 15분 주기 스케줄러
│   ├── external-secret.yaml     # DB·LLM API 키 (Vault 연동)
│   └── networkpolicy.yaml       # 네트워크 격리 정책
└── overlays/
    └── dev/
        ├── kustomization.yaml
        └── patches/
            └── replicas-dev.yaml  # dev 레플리카 수 조정 (1개)
```

## 의존 서비스

| 서비스 | 목적 | 연결 주소 |
|--------|------|----------|
| PostgreSQL (CloudNativePG) | 태스크 상태·에이전트 메모리 저장 | `langraph-agent-db-rw.langraph-agent.svc.cluster.local:5432` |
| SigNoz (OpenTelemetry) | 분산 추적·메트릭·로그 수집 | `signoz-otel-collector.signoz.svc.cluster.local:4318` |
| Vault (via ESO) | LLM API 키·DB 자격증명 주입 | `cluster-secret-store` (ClusterSecretStore) |

## 이미지

| 컴포넌트 | 이미지 경로 | 기본 태그 |
|---------|-----------|---------|
| API 서버 | `registry.example.com/langraph/agent` | `1.0.0-dev.1` |
| 워커 | `registry.example.com/langraph/agent` | `1.0.0-dev.1` (동일 이미지, 다른 커맨드) |
| 스케줄러 | `registry.example.com/langraph/agent` | `1.0.0-dev.1` (동일 이미지, 다른 커맨드) |

## 비밀값 (ExternalSecret)

`external-secret.yaml`이 Vault에서 아래 값을 자동으로 Kubernetes Secret(`langraph-agent-secrets`)으로 동기화합니다.

| Secret 키 | Vault 경로 | 설명 |
|-----------|-----------|------|
| `db_username` | `secret/data/dev/db/langraph` → `username` | DB 사용자명 |
| `db_password` | `secret/data/dev/db/langraph` → `password` | DB 비밀번호 |
| `openai_api_key` | `secret/data/dev/app/langraph` → `openai_api_key` | OpenAI API 키 |
| `anthropic_api_key` | `secret/data/dev/app/langraph` → `anthropic_api_key` | Anthropic API 키 |

환경을 추가할 때는 overlay 패치로 Vault 경로의 `dev`를 `staging` 또는 `prod`로 교체합니다.

```yaml
# overlays/prod/patches/external-secret-prod.yaml
- op: replace
  path: /spec/data/0/remoteRef/key
  value: secret/data/prod/db/langraph
- op: replace
  path: /spec/data/2/remoteRef/key
  value: secret/data/prod/app/langraph
```

## ConfigMap 설정값

`configmap.yaml`에서 관리하는 비밀이 아닌 설정값입니다.

| 키 | 기본값 | 설명 |
|----|--------|------|
| `OTEL_EXPORTER_OTLP_ENDPOINT` | `http://signoz-otel-collector.signoz.svc.cluster.local:4318` | OTel 수집기 주소 |
| `OTEL_SERVICE_NAME` | `langraph-agent` | 추적에서 표시될 서비스 이름 |
| `DB_HOST` | `langraph-agent-db-rw.langraph-agent.svc.cluster.local` | DB 호스트 |
| `DB_PORT` | `5432` | DB 포트 |
| `DB_NAME` | `langraph_agent` | DB 이름 |
| `LOG_LEVEL` | `INFO` | 로그 레벨 (DEBUG / INFO / WARNING / ERROR) |
| `AGENT_MAX_ITERATIONS` | `10` | 에이전트 최대 반복 횟수 |
| `AGENT_TIMEOUT_SECONDS` | `300` | 에이전트 실행 타임아웃 (초) |

## 헬스 체크

API 서버와 워커 모두 `/health` 엔드포인트를 사용합니다.

```
GET http://langraph-agent-api.langraph-agent.svc.cluster.local:8000/health
응답: 200 OK {"status": "ok"}
```

| 프로브 | 경로 | 초기 대기 | 주기 |
|-------|------|---------|------|
| liveness | `/health` | 30초 | 15초 |
| readiness | `/health` | 15초 | 10초 |

## 리소스 사양

### API 서버

| 환경 | CPU request | CPU limit | Memory request | Memory limit |
|------|-------------|-----------|---------------|-------------|
| dev (replicas-dev 패치 후) | 250m | 1000m | 512Mi | 2Gi |
| prod (권장) | 500m | 2000m | 1Gi | 4Gi |

### 스케줄러 (CronJob)

| CPU request | CPU limit | Memory request | Memory limit |
|-------------|-----------|---------------|-------------|
| 100m | 500m | 256Mi | 512Mi |

## 스케줄러 동작

`cronjob-scheduler.yaml` 설정:

- **실행 주기**: `*/15 * * * *` (매 15분)
- **동시 실행 정책**: `Forbid` — 이전 Job이 완료되지 않으면 새 Job 생성 안 함
- **성공 기록 보존**: 3개
- **실패 기록 보존**: 1개
- **실행 커맨드**: `python scheduler.py --trigger-tasks`

## overlay 추가 방법

새 환경(staging, prod) overlay를 추가하려면:

```bash
mkdir -p app-manifests/langraph-agent/overlays/staging/patches
```

```yaml
# overlays/staging/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

resources:
  - ../../base

namespace: langraph-agent-staging

commonLabels:
  environment: staging

images:
  - name: registry.example.com/langraph/agent
    newTag: "1.0.0-rc.1"

patches:
  - path: patches/external-secret-staging.yaml
    target:
      kind: ExternalSecret
      name: langraph-agent-secrets
```

## 보안 설정

- **seccompProfile**: `RuntimeDefault` — 시스템 콜 필터링
- **readOnlyRootFilesystem**: `true` — `/tmp` 볼륨만 쓰기 가능
- **runAsUser**: `1000` — 비루트 사용자
- **capabilities**: `drop: [ALL]` — 모든 Linux 권한 제거
- **allowPrivilegeEscalation**: `false`
