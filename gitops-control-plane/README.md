# GitOps Control Plane

Argo CD 기반 GitOps 제어 플레인 설정 모음입니다.
App-of-Apps 패턴을 통해 모든 클러스터 서비스와 비즈니스 애플리케이션을 단일 진입점으로 관리합니다.

## 디렉토리 구조

```
gitops-control-plane/
├── argocd/                        # Argo CD 핵심 설정
│   ├── namespace.yaml             # argocd 네임스페이스
│   ├── kustomization.yaml         # Kustomize 오버레이 (이미지 교체 + 패치)
│   ├── argocd-cm.yaml             # Argo CD 메인 ConfigMap (저장소, SSO, 알림)
│   ├── argocd-rbac-cm.yaml        # RBAC 정책 (팀별 권한)
│   ├── argocd-notifications-cm.yaml   # Slack 알림 템플릿
│   └── argocd-notifications-secret.yaml  # 알림 채널 자격증명
├── projects/                      # Argo CD AppProject
│   ├── infra-project.yaml         # infra 프로젝트 (환경별 인프라)
│   ├── platform-project.yaml      # platform 프로젝트 (클러스터 공통 서비스)
│   └── apps-project.yaml          # apps 프로젝트 (비즈니스 애플리케이션)
└── apps/                          # App-of-Apps 루트 + ApplicationSet
    ├── app-of-apps.yaml           # 최상위 루트 Application (진입점)
    ├── applicationset-infra.yaml  # 환경별 인프라 ApplicationSet
    ├── applicationset-services.yaml  # 클러스터 서비스 ApplicationSet
    └── applicationset-apps.yaml   # 비즈니스 앱 ApplicationSet (dev/staging/prod)
```

## Argo CD 구성

### 설치 방식

`gitops-control-plane/argocd/kustomization.yaml`이 Argo CD HA 설치 매니페스트를 기반으로 SCP 환경에 맞게 커스터마이징합니다.

- **이미지 교체**: `quay.io/argoproj/argocd` → `registry.example.com/argoproj/argocd:v2.10.0`
- **리소스 제한**: 서버(2CPU/2Gi), Application Controller(4CPU/4Gi) 적용
- **공통 레이블**: `team: platform`, `environment: management`

### Helm Values (환경별)

| 파일 | 대상 환경 | 특이사항 |
|------|----------|---------|
| `cluster-services/argocd/helm-values.yaml` | dev / staging | 단일 레플리카, Istio TLS 오프로드 |
| `cluster-services/argocd/helm-values-prod.yaml` | prod | Redis HA 활성화, 레플리카 2개 |

### 주요 설정 (argocd-cm.yaml)

| 항목 | 값 | 설명 |
|------|-----|------|
| `url` | `https://argocd.example.com` | Argo CD 서버 URL |
| `timeout.reconciliation` | `180s` | 재조정 주기 |
| SSO | SCP IAM OIDC | `https://service.example.internal/realms/scp` |
| 알림 | Slack `#platform-alerts` | 동기화 실패, 헬스 저하 시 |

## AppProject 구성

```mermaid
graph LR
    subgraph "AppProject: infra"
        I1[dev-infra]
        I2[staging-infra]
        I3[prod-infra]
    end
    subgraph "AppProject: platform"
        P1[svc-argocd]
        P2[svc-openbao]
        P3[svc-monitoring]
        P4[svc-cert-manager]
        P5[svc-...]
    end
    subgraph "AppProject: apps"
        A1[dev-user-service]
        A2[staging-user-service]
        A3[prod-user-service]
    end
```

| 프로젝트 | 소스 경로 | 대상 클러스터 | 동기화 방식 |
|---------|----------|-------------|-----------|
| `infra` | `environments/*/infra` | 환경별 SKE 클러스터 | 자동 (dev/staging), 수동 (prod) |
| `platform` | `cluster-services/*` | 관리 클러스터 | 자동 |
| `apps` | `app-manifests/overlays/*` | 환경별 SKE 클러스터 | 자동 (dev/staging), 수동 (prod) |

## App-of-Apps 패턴

```mermaid
graph TD
    ROOT["app-of-apps<br/>(루트 Application)<br/>sync-wave: -10"]

    ROOT --> AS1["infra-applicationset<br/>sync-wave: -5"]
    ROOT --> AS2["services-applicationset<br/>sync-wave: 0"]
    ROOT --> AS3["apps-applicationset<br/>sync-wave: 5"]
    ROOT --> AS4["apps-applicationset-prod<br/>sync-wave: 5"]

    AS1 --> IA1[dev-infra]
    AS1 --> IA2[staging-infra]
    AS1 --> IA3[prod-infra]

    AS2 --> PA1[svc-namespaces]
    AS2 --> PA2[svc-cert-manager]
    AS2 --> PA3[svc-openbao]
    AS2 --> PA4[svc-monitoring]
    AS2 --> PA5[svc-...]

    AS3 --> AA1[dev-user-service]
    AS3 --> AA2[staging-user-service]

    AS4 --> AA3["prod-user-service<br/>(수동 sync)"]
```

### app-of-apps.yaml 핵심 설정

- **소스**: `gitops-control-plane/apps/` 디렉토리 전체
- **동기화**: `selfHeal: true`, `prune: false` (하위 ApplicationSet 자동 복구, 삭제 방지)
- **Sync Wave**: `-10` (가장 먼저 동기화)
- **재시도**: 최대 5회, 최대 3분 백오프

## ApplicationSet 활용 방법

### 1. 인프라 ApplicationSet (applicationset-infra.yaml)

Git Generator가 `environments/*/infra` 디렉토리를 스캔합니다.

```
environments/
├── dev/infra/      → Application: dev-infra     (ske-dev 클러스터)
├── staging/infra/  → Application: staging-infra (ske-staging 클러스터)
└── prod/infra/     → Application: prod-infra    (ske-prod 클러스터)
```

새 환경 추가 시 `environments/{env}/infra/` 디렉토리를 생성하면 자동으로 Application이 생성됩니다.

### 2. 서비스 ApplicationSet (applicationset-services.yaml)

Git Generator가 `cluster-services/*` 디렉토리를 스캔합니다.

```
cluster-services/
├── cert-manager/   → Application: svc-cert-manager  (Wave -3)
├── openbao/        → Application: svc-openbao        (Wave -2)
└── monitoring/     → Application: svc-monitoring     (Wave 1)
```

새 클러스터 서비스 추가 시 `cluster-services/{서비스명}/kustomization.yaml`을 생성하면 자동으로 `svc-{서비스명}` Application이 생성됩니다.

**Sync Wave 자동 할당 규칙:**

| Wave | 대상 컴포넌트 |
|------|-------------|
| -5 | namespaces, storage, coredns |
| -3 | cert-manager |
| -2 | openbao, secrets, external-secrets |
| -1 | istio-system, service-mesh |
| 0 | argocd, rbac |
| 1 | monitoring, logging |
| 2 | network-policies |
| 5 | kyverno, kyverno-policies |
| 10 | 그 외 모든 컴포넌트 |

### 3. 앱 ApplicationSet (applicationset-apps.yaml)

Matrix Generator(Git × List)가 `app-manifests/overlays/{env}/{app}` 구조를 스캔합니다.

```
app-manifests/overlays/
├── dev/
│   ├── user-service/   → Application: dev-user-service
│   └── api-gateway/    → Application: dev-api-gateway
├── staging/
│   └── user-service/   → Application: staging-user-service
└── prod/
    └── user-service/   → Application: prod-user-service (수동 sync)
```

**환경별 동기화 정책:**

| 환경 | 자동 동기화 | Prune | 클러스터 |
|------|-----------|-------|---------|
| dev | O | O | ske-dev |
| staging | O | O | ske-staging |
| prod | X (수동만) | O | ske-prod |

## GitLab 연동 설정

### 저장소 인증 (argocd-cm.yaml)

```yaml
repositories:
  - url: https://git.example.com/platform/scp-gitops-gemini.git
    type: git
    name: scp-gitops-main
    passwordSecret:
      name: argocd-repo-secret
      key: password
    usernameSecret:
      name: argocd-repo-secret
      key: username
  - url: https://registry.example.com/chartrepo/platform
    type: helm
    name: scp-helm-registry
```

### 저장소 인증 Secret 생성

```bash
# GitLab 저장소 인증
kubectl create secret generic argocd-repo-secret \
  -n argocd \
  --from-literal=username=argocd-bot \
  --from-literal=password=<GITLAB_TOKEN>

# Harbor Helm 레지스트리 인증
kubectl create secret generic argocd-helm-secret \
  -n argocd \
  --from-literal=username=<HARBOR_USER> \
  --from-literal=password=<HARBOR_PASSWORD>
```

## RBAC 권한 구조

SCP IAM 그룹과 연동되며 `argocd-rbac-cm.yaml`에서 관리됩니다.

| SCP IAM 그룹 | Argo CD 역할 | 권한 범위 |
|------------|-------------|---------|
| `scp-platform-admin` | `platform-admin` | 전체 관리 (클러스터/저장소/프로젝트) |
| `scp-infra-team` | `infra-team` | infra 프로젝트 조회/동기화/수정 (삭제 불가) |
| `scp-dev-team` | `dev-team` | apps 프로젝트 조회/동기화/재시작 (삭제 불가) |
| `scp-platform-team` | `platform-team` | platform 프로젝트 전체 관리 |
| `scp-readonly` | `readonly` | 전체 조회 전용 |

미인증 사용자 기본값: `role:readonly`

## Prod 환경 배포 절차

Prod 환경은 자동 동기화가 비활성화되어 있어 명시적인 승인이 필요합니다.

```bash
# 1. 동기화 대상 확인
argocd app diff prod-user-service

# 2. 수동 동기화 실행
argocd app sync prod-user-service

# 3. 동기화 상태 확인
argocd app wait prod-user-service --health --timeout 300
```

> **주의**: Prod 환경은 운영 시간(20:00~06:00 KST) 동안 SyncWindow deny 정책이 적용됩니다 (`platform-project.yaml` 참고).

## 문제 해결

```bash
# Application 동기화 강제 실행
argocd app sync <app-name> --force

# Application 리소스 상태 확인
argocd app get <app-name>

# 동기화 히스토리 확인
argocd app history <app-name>

# ApplicationSet 재생성 (주의: 하위 Application 재생성)
kubectl delete applicationset services-applicationset -n argocd
kubectl apply -f gitops-control-plane/apps/applicationset-services.yaml
```
