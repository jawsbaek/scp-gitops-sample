# App Manifests

SCP GitOps 프로젝트의 Kubernetes 애플리케이션 매니페스트 저장소입니다.
Kustomize 기반의 base/overlay 패턴으로 환경별 설정을 분리 관리합니다.

## 디렉토리 구조

```
app-manifests/
├── base/                          # 샘플 앱 — 신규 앱 작성 참고 템플릿
│   ├── kustomization.yaml         # 공통 레이블·어노테이션·이미지 설정
│   ├── deployment.yaml            # Deployment (보안 컨텍스트·헬스체크 포함)
│   ├── service.yaml               # ClusterIP 서비스
│   ├── hpa.yaml                   # HorizontalPodAutoscaler
│   ├── rollout.yaml               # Argo Rollouts (Canary 배포용)
│   └── analysis-template.yaml     # Rollout 성공률 분석 (Prometheus 연동)
│
├── overlays/                      # 샘플 앱 환경별 overlay
│   ├── dev/
│   │   ├── kustomization.yaml     # 레플리카 1, 리소스 절약, 이미지 *-dev.1
│   │   └── networkpolicy.yaml     # 동일 네임스페이스 통신 허용
│   ├── staging/
│   │   ├── kustomization.yaml     # 레플리카 2, prod와 유사 리소스, 이미지 *-rc.1
│   │   └── networkpolicy.yaml
│   └── prod/
│       ├── kustomization.yaml     # 레플리카 3+, 토폴로지 분산, 이미지 x.y.z
│       ├── pdb.yaml               # PodDisruptionBudget (minAvailable: 2)
│       └── networkpolicy.yaml
│
├── itop/                          # iTop — IT 운영 관리 포털 (ITSM)
│   ├── base/
│   │   ├── kustomization.yaml
│   │   ├── deployment.yaml
│   │   ├── service.yaml
│   │   ├── configmap.yaml
│   │   ├── external-secret.yaml   # ESO ExternalSecret (Vault 연동)
│   │   └── networkpolicy.yaml
│   └── overlays/
│       └── dev/
│           └── kustomization.yaml
│
├── langraph-agent/                # LangGraph AI 에이전트 (API + Worker + Scheduler)
│   ├── base/
│   │   ├── kustomization.yaml
│   │   ├── deployment-api.yaml    # FastAPI 서버
│   │   ├── deployment-worker.yaml # 백그라운드 워커
│   │   ├── service.yaml
│   │   ├── serviceaccount.yaml
│   │   ├── configmap.yaml         # OTEL·DB 엔드포인트 설정
│   │   ├── cronjob-scheduler.yaml # 15분 주기 태스크 트리거
│   │   ├── external-secret.yaml   # DB·LLM API 키 (Vault 연동)
│   │   └── networkpolicy.yaml
│   └── overlays/
│       └── dev/
│           ├── kustomization.yaml
│           └── patches/
│               └── replicas-dev.yaml
│
└── umami/                         # Umami — 웹 분석 플랫폼
    ├── base/
    │   ├── kustomization.yaml
    │   ├── deployment.yaml
    │   ├── service.yaml
    │   ├── external-secret.yaml
    │   └── networkpolicy.yaml
    └── overlays/
        └── dev/
            └── kustomization.yaml
```

## 앱 목록

| 앱 | 네임스페이스 | 역할 | 이미지 |
|----|-------------|------|--------|
| sample-app | dev / staging / prod | 신규 앱 작성용 참고 템플릿 | `registry.example.com/sample/app` |
| itop | itop | IT 운영 관리 포털 (ITSM/CMDB) | `registry.example.com/itop/itop` |
| langraph-agent | langraph-agent | LangGraph 기반 AI 에이전트 플랫폼 | `registry.example.com/langraph/agent` |
| umami | umami | 프라이버시 중심 웹 분석 | `registry.example.com/umami/umami` |

## 환경별 Kustomize Overlay 패턴

각 앱은 `base/` 디렉토리에 공통 설정을 두고, 환경별 `overlays/{env}/`에서 차이점만 재정의합니다.

### 환경별 주요 차이

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| 레플리카 수 | 1 | 2 | 3 이상 |
| 이미지 태그 형식 | `x.y.z-dev.N` | `x.y.z-rc.N` | `x.y.z` |
| 리소스 요청/제한 | 최소 (절약) | prod와 동일 | 충분히 할당 |
| HPA 최대 레플리카 | 3 | 6 | 20 |
| PodDisruptionBudget | 없음 | 없음 | 있음 (minAvailable: 2) |
| 토폴로지 분산 | 없음 | 없음 | 강제 (hostname + zone) |
| 종료 대기 | 30초 | 30초 | 60초 |
| ConfigMap LOG_LEVEL | debug | info | warn |

### Argo CD 동기화 정책

| 환경 | 동기화 방식 | 트리거 |
|------|------------|--------|
| dev | 자동 | Push to `main` |
| staging | 자동 | 태그 `v*.*.*-rc.*` |
| prod | 수동 승인 | 태그 `v*.*.*` |

## 새로운 앱 추가 절차

### 1단계: 디렉토리 생성

```bash
APP=my-new-app
mkdir -p app-manifests/${APP}/base
mkdir -p app-manifests/${APP}/overlays/{dev,staging,prod}
```

### 2단계: base 매니페스트 작성

`base/` 디렉토리에 아래 파일을 생성합니다. `sample-app`의 base를 참고하세요.

**필수 파일:**

```
base/
├── kustomization.yaml   # 리소스 목록 + 공통 레이블 + 이미지 설정
├── deployment.yaml      # 보안 컨텍스트 필수 (아래 체크리스트 참고)
└── service.yaml         # ClusterIP (외부 노출은 Ingress 별도 관리)
```

**선택 파일:**

```
base/
├── hpa.yaml             # 오토스케일링 필요 시
├── serviceaccount.yaml  # 전용 ServiceAccount 필요 시
├── configmap.yaml       # 비밀이 아닌 설정값
├── external-secret.yaml # 비밀값 (Vault 연동)
└── networkpolicy.yaml   # 네트워크 격리 정책
```

### 3단계: kustomization.yaml 작성

```yaml
# base/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

resources:
  - deployment.yaml
  - service.yaml
  # 필요한 파일 추가

commonLabels:
  app.kubernetes.io/name: my-new-app
  app.kubernetes.io/part-of: scp-gitops
  team: platform           # 팀명 기입
  managed-by: gitops

images:
  - name: registry.example.com/my-team/my-new-app
    newTag: "1.0.0"
```

### 4단계: overlay 작성

```yaml
# overlays/dev/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

resources:
  - ../../base

namespace: my-new-app-dev

commonLabels:
  environment: dev

images:
  - name: registry.example.com/my-team/my-new-app
    newTag: "1.0.0-dev.1"

patches:
  - target:
      kind: Deployment
      name: my-new-app
    patch: |-
      - op: replace
        path: /spec/replicas
        value: 1
```

### 5단계: Argo CD Application 등록

`cluster-services/argocd/apps/` 디렉토리에 Application 매니페스트를 추가합니다.

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: my-new-app-dev
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://git.example.com/gitops/scp-gitops-gemini.git
    targetRevision: main
    path: app-manifests/my-new-app/overlays/dev
  destination:
    server: https://kubernetes.default.svc
    namespace: my-new-app-dev
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
```

### 6단계: Deployment 보안 체크리스트

새 Deployment 작성 시 아래 항목을 반드시 포함해야 합니다 (Kyverno 정책 강제).

```yaml
spec:
  template:
    spec:
      # Pod 수준 보안 컨텍스트
      securityContext:
        runAsNonRoot: true
        runAsUser: 1000       # root(0) 금지
        runAsGroup: 1000
        fsGroup: 1000
        seccompProfile:
          type: RuntimeDefault

      containers:
        - name: app
          # 컨테이너 수준 보안 컨텍스트
          securityContext:
            runAsNonRoot: true
            runAsUser: 1000
            readOnlyRootFilesystem: true    # 읽기 전용 루트 파일시스템
            allowPrivilegeEscalation: false # 권한 상승 금지
            capabilities:
              drop: [ALL]                   # 모든 Linux 권한 제거

          # 리소스 제한 필수 (requests + limits 모두)
          resources:
            requests:
              cpu: "100m"
              memory: "128Mi"
            limits:
              cpu: "500m"
              memory: "512Mi"

          # 헬스 체크 필수
          livenessProbe: ...
          readinessProbe: ...

      # 이미지 풀 시크릿 (SCP Harbor)
      imagePullSecrets:
        - name: scp-registry-secret
```

## 이미지 태그 업데이트 방법

### 방법 1: Argo CD Image Updater (자동)

`annotations`에 Image Updater 설정을 추가하면 Harbor에 새 이미지 푸시 시 자동으로 PR을 생성합니다.

```yaml
# Argo CD Application에 추가
metadata:
  annotations:
    argocd-image-updater.argoproj.io/image-list: |
      app=registry.example.com/my-team/my-new-app
    argocd-image-updater.argoproj.io/app.update-strategy: semver
    argocd-image-updater.argoproj.io/app.allow-tags: regexp:^1\.\d+\.\d+-dev\.\d+$
    argocd-image-updater.argoproj.io/write-back-method: git
    argocd-image-updater.argoproj.io/git-branch: main
```

### 방법 2: kustomization.yaml 직접 수정 (수동)

```yaml
# overlays/prod/kustomization.yaml
images:
  - name: registry.example.com/my-team/my-new-app
    newTag: "1.2.3"          # 새 버전으로 변경
    # 프로덕션은 digest 사용 권장 (immutable):
    # digest: sha256:abcdef1234567890...
```

### 방법 3: CI/CD 파이프라인에서 sed 패치

```bash
# GitLab CI에서 태그 업데이트 후 커밋
NEW_TAG="${CI_COMMIT_TAG}"
sed -i "s/newTag: .*/newTag: \"${NEW_TAG}\"/" \
  app-manifests/my-new-app/overlays/prod/kustomization.yaml
git commit -am "chore: update my-new-app to ${NEW_TAG}"
git push
```

### 이미지 태그 규칙

| 환경 | 태그 패턴 | 예시 |
|------|----------|------|
| dev | `x.y.z-dev.N` | `1.2.3-dev.5` |
| staging | `x.y.z-rc.N` | `1.2.3-rc.1` |
| prod | `x.y.z` | `1.2.3` |

> **주의:** `latest` 태그는 SCP 보안 정책상 절대 사용 금지입니다.

## 앱별 헬스 체크 설정 방법

### HTTP 엔드포인트 기반 (권장)

```yaml
livenessProbe:
  httpGet:
    path: /healthz      # 앱이 살아있는지 (프로세스 재시작 기준)
    port: http
  initialDelaySeconds: 15
  periodSeconds: 20
  timeoutSeconds: 5
  failureThreshold: 3

readinessProbe:
  httpGet:
    path: /readyz       # 트래픽 수신 가능한지 (서비스 연결 기준)
    port: http
  initialDelaySeconds: 5
  periodSeconds: 10
  timeoutSeconds: 3
  failureThreshold: 3

startupProbe:           # 시작 시간이 긴 앱 (JVM, 대형 ML 모델 등)
  httpGet:
    path: /healthz
    port: http
  initialDelaySeconds: 10
  periodSeconds: 5
  failureThreshold: 30  # 최대 150초(5s × 30) 대기
```

### 앱 유형별 헬스 체크 경로

| 앱 유형 | liveness 경로 | readiness 경로 |
|---------|--------------|---------------|
| FastAPI / uvicorn | `/health` | `/health` |
| Next.js (Umami) | `/api/health` | `/api/health` |
| PHP (iTop) | `/` | `/` |
| 일반 HTTP 서버 | `/healthz` | `/readyz` |

### TCP / Exec 기반 (HTTP 미지원 앱)

```yaml
# TCP 소켓 확인
livenessProbe:
  tcpSocket:
    port: 5432
  initialDelaySeconds: 10
  periodSeconds: 15

# 커맨드 실행 확인
readinessProbe:
  exec:
    command: ["pg_isready", "-U", "postgres"]
  initialDelaySeconds: 5
  periodSeconds: 10
```

## 비밀값 관리 (ESO ExternalSecret 패턴)

모든 비밀값은 코드에 직접 작성하지 않고 **External Secrets Operator(ESO)**를 통해 Vault에서 주입합니다.

### ExternalSecret 기본 구조

```yaml
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: my-app-secrets
  namespace: my-app
spec:
  # Vault 동기화 주기
  refreshInterval: 5m

  # 클러스터 전역 SecretStore 참조
  secretStoreRef:
    name: cluster-secret-store
    kind: ClusterSecretStore

  # 생성할 Kubernetes Secret
  target:
    name: my-app-secrets
    creationPolicy: Owner   # ESO가 Secret 소유권 관리 (삭제 시 함께 삭제)

  # Vault 경로 → Kubernetes Secret 키 매핑
  data:
    - secretKey: db_password          # k8s Secret 키
      remoteRef:
        key: secret/data/dev/db/my-app  # Vault 경로 (KV v2)
        property: password              # Vault 필드명
```

### Vault 경로 규칙

```
secret/data/{환경}/{카테고리}/{앱명}
  환경: dev | staging | prod
  카테고리: db | app | infra | tls
  앱명: itop | langraph-agent | umami | ...

예시:
  secret/data/dev/db/itop          → DB 자격증명
  secret/data/prod/app/langraph    → LLM API 키
  secret/data/staging/tls/ingress  → TLS 인증서
```

### Deployment에서 Secret 참조

```yaml
# 방법 1: 개별 키 참조
env:
  - name: DB_PASSWORD
    valueFrom:
      secretKeyRef:
        name: my-app-secrets
        key: db_password

# 방법 2: Secret 전체 환경변수로 주입 (키 이름 = 환경변수 이름)
envFrom:
  - secretRef:
      name: my-app-secrets
```

### 환경별 Vault 경로 분리

overlay에서 ExternalSecret을 패치하여 환경별 Vault 경로를 지정합니다.

```yaml
# overlays/prod/patches/external-secret-prod.yaml
- op: replace
  path: /spec/data/0/remoteRef/key
  value: secret/data/prod/db/my-app   # prod Vault 경로로 교체
```

### 비밀값 관리 규칙

- `.env`, `*.key`, `*.pem`, `credentials*` 파일은 저장소에 절대 커밋 금지
- Kubernetes Secret은 직접 생성하지 않고 ExternalSecret만 커밋
- `refreshInterval: 5m` — Vault 값 변경 후 최대 5분 내 자동 반영
- `creationPolicy: Owner` — ExternalSecret 삭제 시 Secret도 함께 정리됨

## 공통 레이블 규칙

모든 리소스에 아래 레이블을 포함해야 합니다 (Kyverno `require-labels` 정책 강제).

```yaml
labels:
  app.kubernetes.io/name: <앱명>        # 필수
  app.kubernetes.io/part-of: scp-gitops # 필수
  team: <팀명>                           # 필수
  managed-by: gitops                     # 필수
  environment: <dev|staging|prod>        # overlay에서 추가
```

## Argo CD Sync Wave 순서

리소스 배포 순서는 `argocd.argoproj.io/sync-wave` 어노테이션으로 제어합니다.

| Wave | 리소스 유형 | 예시 |
|------|------------|------|
| 0 | PodDisruptionBudget, NetworkPolicy | prod 안정성 보장 리소스 먼저 |
| 1 | Deployment, Service | 앱 본체 |
| 2 | HPA, Ingress | 앱 배포 후 스케일링 설정 |

## 관련 문서

- [Kustomize 패턴 가이드](./KUSTOMIZE_PATTERNS.md)
- [iTop 앱 가이드](./itop/README.md)
- [LangGraph Agent 앱 가이드](./langraph-agent/README.md)
- [Umami 앱 가이드](./umami/README.md)
- [이미지 ID 가이드](../docs/guides/image-id-guide.md)
- [보안 정책](../policies/README.md)
