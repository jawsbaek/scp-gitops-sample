# 리뷰 #2: GitOps 컨트롤 플레인 개선사항

> **범위**: `gitops-control-plane/`
> **발견일**: 2026-03-04
> **심각도 분포**: CRITICAL 2건 / HIGH 2건 / MEDIUM 2건

---

## 학습 포인트

이 프로젝트는 Argo CD의 **App-of-Apps 패턴**을 사용합니다. 계층 구조를 먼저 이해합니다.

```
gitops-control-plane/
├── argocd/                          # Argo CD 자체 설정
│   ├── argocd-cm.yaml               # ConfigMap (저장소 연결)
│   ├── argocd-rbac-cm.yaml          # RBAC (역할/권한)
│   ├── kustomization.yaml           # Kustomize 정의
│   └── namespace.yaml
├── projects/                        # AppProject (프로젝트 범위 제한)
│   ├── apps-project.yaml            # 비즈니스 앱 프로젝트
│   ├── platform-project.yaml        # 플랫폼 서비스 프로젝트
│   └── infra-project.yaml           # 인프라 프로젝트
└── apps/                            # Application / ApplicationSet
    ├── app-of-apps.yaml             # 루트 앱 (sync-wave: -10)
    ├── applicationset-services.yaml # 플랫폼 서비스 (sync-wave: 0)
    ├── applicationset-infra.yaml    # 인프라 (sync-wave: 0)
    └── applicationset-apps.yaml     # 비즈니스 앱 (sync-wave: 5)
```

### 배포 순서 (sync-wave)

```
-10  app-of-apps (루트)         ← 다른 ApplicationSet을 생성
 0   applicationset-services    ← monitoring, logging, istio 배포
 0   applicationset-infra       ← cert-manager, external-secrets 배포
 5   applicationset-apps        ← 비즈니스 애플리케이션 배포
```

---

## CRITICAL-01: ApplicationSet YAML 들여쓰기 오류

**파일**: `gitops-control-plane/apps/applicationset-apps.yaml:29-34`

### 현재 코드

```yaml
          - git:
              repoURL: https://git.example.com/platform/scp-gitops-gemini.git
              revision: HEAD
              directories:
                - path: "app-manifests/overlays/dev/*"       # 16칸
                - path: "app-manifests/overlays/staging/*"   # 16칸
              # 특정 패턴 제외
              - path: "app-manifests/overlays/*/base"        # 14칸 ← 오류!
                exclude: true
```

### 문제점

YAML 들여쓰기 차이를 정밀하게 봅니다:

```
              directories:              ← 14칸 들여쓰기 (키)
                - path: "...dev/*"      ← 16칸 들여쓰기 (directories의 자식)
                - path: "...staging/*"  ← 16칸 들여쓰기 (directories의 자식)
              - path: "...*/base"       ← 14칸 들여쓰기 (directories의 형제!)
                exclude: true
```

line 33의 `- path:`가 14칸 들여쓰기로, `directories` 배열의 자식(16칸)이 아니라 **git generator 객체의 형제 요소**로 파싱됩니다.

**동일한 오류가 prod ApplicationSet에도 존재합니다** (line 134):

```yaml
              directories:
                - path: "app-manifests/overlays/prod/*"      # 16칸
              - path: "app-manifests/overlays/prod/base"     # 14칸 ← 오류!
                exclude: true
```

### 학습: YAML 파싱과 들여쓰기

YAML에서 배열 항목(`-`)의 위치가 곧 소속을 결정합니다:

```yaml
# 올바른 구조
directories:
  - path: "a"    # directories[0]
  - path: "b"    # directories[1]
  - path: "c"    # directories[2]
    exclude: true

# 잘못된 구조 (현재 코드)
directories:
  - path: "a"    # directories[0]
  - path: "b"    # directories[1]
- path: "c"      # directories의 자식이 아님!
  exclude: true
```

### 수정 방법

```yaml
              directories:
                - path: "app-manifests/overlays/dev/*"
                - path: "app-manifests/overlays/staging/*"
                # 특정 패턴 제외
                - path: "app-manifests/overlays/*/base"
                  exclude: true
```

---

## CRITICAL-02: 외부 Helm 저장소가 AppProject sourceRepos에 허용됨

**파일**: `gitops-control-plane/projects/platform-project.yaml:18-27`

### 현재 코드

```yaml
  sourceRepos:
    - "https://git.example.com/platform/scp-gitops-gemini.git"
    - "https://registry.example.com/chartrepo/platform"
    # 외부 Helm 저장소 (내부 미러 사용 권장)
    - "https://istio-release.storage.googleapis.com/charts"
    - "https://charts.signoz.io"
    - "https://open-telemetry.github.io/opentelemetry-helm-charts"
    - "https://helm.releases.hashicorp.com"
    - "https://charts.external-secrets.io"
```

### 문제점

CLAUDE.md 금지 사항: *"외부 Helm 차트 / 비인가 이미지 레지스트리 → 공급망 보안 위반"*

`cluster-services/monitoring/kustomization.yaml`에서는 `registry.example.com`을 올바르게 사용하고 있습니다. 하지만 AppProject 수준에서 외부 저장소가 **허용 목록에 포함**되어 있어:

1. 누군가 외부 차트를 직접 참조하는 Application을 새로 만들 수 있음
2. AppProject는 **허용 범위(allowlist)**를 정의하므로, 여기에 있으면 **사용 가능**

### 학습: AppProject의 `sourceRepos` 역할

```yaml
spec:
  sourceRepos:
    - "https://..."   # 이 프로젝트의 App이 참조할 수 있는 소스 목록
```

AppProject는 Argo CD의 **멀티테넌시 격리** 단위입니다. `sourceRepos`에 URL이 있으면 해당 프로젝트의 Application이 그 소스를 사용할 수 있습니다. 외부 URL이 포함되면 **공급망 공격 벡터**가 됩니다.

### 수정 방법

외부 차트는 Harbor에 미러링 후 내부 URL만 사용:

```yaml
  sourceRepos:
    - "https://git.example.com/platform/scp-gitops-gemini.git"
    - "https://registry.example.com/chartrepo/platform"
    # 외부 Helm 차트는 registry.example.com/chartrepo/platform에 미러링하여 사용
```

---

## HIGH-01: Argo CD RBAC에 롤백/재시도 권한 누락

**파일**: `gitops-control-plane/argocd/argocd-rbac-cm.yaml:42-44`

### 현재 코드

```yaml
# 개발팀: 앱 프로젝트 동기화 권한 (삭제 불가)
p, role:dev-team, applications, sync, apps/*, allow
p, role:dev-team, applications, action/restart, apps/*, allow
```

### 문제점

dev-team 역할이 할 수 있는 것:
- `sync` — 배포 동기화
- `action/restart` — Pod 재시작

할 수 **없는** 것:
- `action/rollback` — 이전 버전으로 롤백
- `action/retry` — 실패한 sync 재시도

배포 실패 시 개발팀이 자체적으로 롤백할 수 없어 **모든 장애 대응이 플랫폼팀 에스컬레이션**을 거쳐야 합니다.

### 학습: Argo CD RBAC 구조

```
p, <역할>, <리소스>, <액션>, <프로젝트>/<앱>, allow|deny
```

- `applications` — Application 리소스
- `sync` — 동기화 실행
- `action/*` — 앱에 대한 특정 작업 (restart, rollback, retry 등)
- `get` — 읽기 전용
- `delete` — 삭제

### 수정 방법

```yaml
p, role:dev-team, applications, sync, apps/*, allow
p, role:dev-team, applications, action/restart, apps/*, allow
p, role:dev-team, applications, action/rollback, apps/*, allow
p, role:dev-team, applications, action/retry, apps/*, allow
```

---

## HIGH-02: Argo CD Secret 생성 메커니즘 미문서화

**파일**: `gitops-control-plane/argocd/argocd-cm.yaml:16-34`

### 현재 코드

```yaml
repositories: |
  - url: https://git.example.com/platform/scp-gitops-gemini.git
    passwordSecret:
      name: argocd-repo-secret     # ← 이 Secret은 어디서?
      key: password
    usernameSecret:
      name: argocd-repo-secret
      key: username
  - url: https://registry.example.com/chartrepo/platform
    passwordSecret:
      name: argocd-helm-secret     # ← 이 Secret은 어디서?
      key: password
```

### 문제점

ConfigMap이 두 개의 Secret(`argocd-repo-secret`, `argocd-helm-secret`)을 참조하지만:

1. Secret 생성 YAML이 kustomization에 포함되지 않음
2. Secret 생성 절차가 문서화되지 않음
3. 자격 증명 갱신(rotation) 절차가 없음

운영자가 수동으로 Secret을 생성해야 하며, 팀원이 바뀌면 이 지식이 유실됩니다.

### 학습: GitOps에서 Secret 관리

Secret은 Git에 저장하면 안 되므로, 일반적으로:
1. **Sealed Secrets** — 암호화된 Secret을 Git에 저장, 클러스터에서 복호화
2. **External Secrets Operator** — AWS Secrets Manager/Vault에서 동적으로 Secret 생성
3. **SOPS** — 키 관리 서비스로 YAML 파일 암호화

이 프로젝트에서는 External Secrets Operator가 `platform-project.yaml`의 namespace에 포함되어 있으므로, ESO 기반 관리가 적합합니다.

---

## MEDIUM-01: App-of-Apps pruning 전략 불명확

**파일**: `gitops-control-plane/apps/app-of-apps.yaml:32-46`

### 현재 코드

```yaml
syncPolicy:
  automated:
    prune: false      # 자동 삭제 비활성화
    selfHeal: true
```

그리고 ApplicationSet에서:
```yaml
syncPolicy:
  preserveResourcesOnDeletion: true   # 앱 삭제 시 리소스 보존
```

### 문제점

두 설정의 조합:
- `prune: false` → 삭제된 ApplicationSet이 Argo CD에 남음
- `preserveResourcesOnDeletion: true` → ApplicationSet 삭제 시 하위 리소스 보존

결과: **고아(orphan) 리소스가 축적**됩니다. 시간이 지나면 수동 정리가 필요합니다.

### 학습: Argo CD prune 동작

| 설정 | 효과 |
|------|------|
| `prune: true` | Git에서 제거된 리소스를 클러스터에서도 삭제 |
| `prune: false` | Git에서 제거해도 클러스터 리소스는 유지 |
| `selfHeal: true` | 수동 변경(kubectl edit 등)을 Git 상태로 되돌림 |
| `preserveResourcesOnDeletion: true` | ApplicationSet 삭제 시 생성한 리소스 보존 |

프로덕션에서 `prune: false`는 안전하지만, 정리 절차를 문서화해야 합니다.

---

## MEDIUM-02: SyncWindow의 manualSync 설정 재검토

**파일**: `gitops-control-plane/projects/platform-project.yaml:108-118`

### 현재 코드

```yaml
  syncWindows:
    - kind: deny
      schedule: "0 20 * * *"   # 매일 20:00
      duration: 10h            # 06:00까지
      applications: ["*"]
      clusters: ["https://k8s-api.example.com:6443"]
      namespaces: ["*"]
      manualSync: true         # deny 기간에도 수동 sync 허용
```

### 동작 분석

- 매일 20:00~06:00 자동 sync 차단
- `manualSync: true` → 이 기간에도 **수동 sync는 허용**

이 설정 자체는 합리적입니다 (야간 자동 배포 차단, 긴급 패치는 수동으로 허용). 다만, `applicationset-apps.yaml`의 prod ApplicationSet에도 유사한 SyncWindow가 있는지 확인이 필요합니다. prod ApplicationSet은 `automated` 블록이 없어(line 171-183) 이미 수동 전용이므로, SyncWindow가 중복될 수 있습니다.

---

## 아키텍처 이해: Hub-and-Spoke

```
┌───────────────────────────────────────┐
│  이 GitHub 저장소 (템플릿)             │
│  ┌─────────────────────────────────┐  │
│  │  gitops-control-plane/          │  │
│  │  ├── app-of-apps.yaml           │  │  ← 루트 Application
│  │  ├── applicationset-*.yaml      │  │  ← 환경별 App 자동 생성
│  │  └── projects/*.yaml            │  │  ← 프로젝트 격리
│  └─────────────────────────────────┘  │
└───────────────┬───────────────────────┘
                │ 태그(v*.*.*) 기반 트리거
                ▼
┌──────────────────────────────────────┐
│  GitLab (각 환경별 독립 저장소)        │
│  ├── dev GitLab → dev Argo CD        │  auto-sync
│  ├── staging GitLab → staging ArgoCD │  auto-sync
│  └── prod GitLab → prod Argo CD     │  manual-sync
└──────────────────────────────────────┘
```

핵심: 이 GitHub 저장소는 **소스 오브 트루스(Source of Truth)의 템플릿**입니다. 실제 배포는 각 환경의 GitLab 저장소를 통해 이루어집니다.

---

## 다음 단계

- [03-cluster-services.md](./03-cluster-services.md) — 모니터링, 서비스 메시, 로깅
