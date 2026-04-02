<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# gitops-control-plane/ — Argo CD GitOps 제어 플레인

Argo CD 기반 GitOps 제어 플레인으로 App-of-Apps 패턴을 통해 모든 클러스터 서비스와 애플리케이션을 단일 진입점으로 관리합니다.

## Purpose

- **GitOps 중앙화**: 모든 배포를 Git 리포지토리에서 관리
- **App-of-Apps 패턴**: 계층적 Application 구조로 복잡성 해결
- **환경별 관리**: dev/staging/prod 별도 동기화 정책
- **RBAC 통합**: SCP IAM과 연동된 권한 관리

## Key Files

| 디렉토리 | 파일 | 설명 |
|---------|------|------|
| `argocd/` | `kustomization.yaml` | Argo CD HA 설치 (이미지 교체, 패치) |
| | `argocd-cm.yaml` | 메인 설정 (저장소, SSO, 알림) |
| | `argocd-rbac-cm.yaml` | RBAC 정책 (팀별 권한) |
| | `argocd-notifications-cm.yaml` | Slack 알림 템플릿 |
| | `argocd-notifications-secret.yaml` | Slack 채널 토큰 |
| `projects/` | `infra-project.yaml` | 인프라 AppProject (environments/*) |
| | `platform-project.yaml` | 플랫폼 AppProject (cluster-services/*) |
| | `apps-project.yaml` | 애플리케이션 AppProject (app-manifests/*) |
| `apps/` | `app-of-apps.yaml` | 최상위 루트 Application |
| | `applicationset-infra.yaml` | 환경별 인프라 ApplicationSet |
| | `applicationset-services.yaml` | 클러스터 서비스 ApplicationSet |
| | `applicationset-apps.yaml` | 비즈니스 앱 ApplicationSet |

## For AI Agents

### Working In This Directory

#### Argo CD 접근

```bash
# Argo CD 서버 포트 포워딩
kubectl port-forward -n argocd svc/argocd-server 8080:443

# 브라우저: https://localhost:8080
# 기본 username: admin
# 비밀번호 조회:
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d

# ArgoCD CLI 로그인
argocd login localhost:8080
```

#### App-of-Apps 상태 확인

```bash
# 루트 Application 상태
argocd app get app-of-apps

# 하위 ApplicationSet 확인
argocd app list | grep -E "applicationset-"

# 환경별 Application 확인
argocd app list | grep -E "dev-|staging-|prod-"
```

#### Argo CD 설정 수정

```bash
# ConfigMap 편집 (저장소, SSO 설정)
kubectl edit cm argocd-cm -n argocd

# RBAC 정책 편집
kubectl edit cm argocd-rbac-cm -n argocd

# 알림 설정 편집
kubectl edit cm argocd-notifications-cm -n argocd

# 변경 후 Pod 재시작 (변경사항 반영)
kubectl rollout restart deployment/argocd-server -n argocd
```

#### Application 동기화

```bash
# 동기화 대상 확인
argocd app diff <app-name>

# 자동 동기화 (dev/staging)
argocd app sync <app-name>

# 강제 동기화
argocd app sync <app-name> --force

# 동기화 상태 대기
argocd app wait <app-name> --health --timeout 300
```

### Common Patterns

#### App-of-Apps 구조

```yaml
# apps/app-of-apps.yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: app-of-apps
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://gitlab.scp.internal/gitops/scp-gitops-gemini.git
    targetRevision: main
    path: gitops-control-plane/apps
  destination:
    server: https://kubernetes.default.svc
    namespace: argocd
  syncPolicy:
    automated:
      prune: false      # ApplicationSet 삭제 방지
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

#### ApplicationSet (Git Generator)

```yaml
# applicationset-services.yaml
apiVersion: argoproj.io/v1alpha1
kind: ApplicationSet
metadata:
  name: services-applicationset
  namespace: argocd
spec:
  generators:
    - git:
        repoURL: https://gitlab.scp.internal/gitops/scp-gitops-gemini.git
        revision: main
        directories:
          - path: cluster-services/*
  template:
    metadata:
      name: svc-{{ path.baselname }}
    spec:
      project: platform
      source:
        repoURL: https://gitlab.scp.internal/gitops/scp-gitops-gemini.git
        targetRevision: main
        path: '{{ path.path }}'
      destination:
        server: https://kubernetes.default.svc
      syncPolicy:
        automated:
          prune: true
          selfHeal: true
```

#### AppProject 정의

```yaml
# projects/platform-project.yaml
apiVersion: argoproj.io/v1alpha1
kind: AppProject
metadata:
  name: platform
  namespace: argocd
spec:
  # 소스 저장소 (Git + Helm)
  sourceRepos:
    - 'https://gitlab.scp.internal/*'
    - 'https://harbor.scp.internal/chartrepo/*'
  
  # 배포 대상 클러스터
  destinations:
    - namespace: '*'
      server: 'https://kubernetes.default.svc'
  
  # 정책: 자동 승인
  clusterResourceWhitelist:
    - group: '*'
      kind: '*'
  
  # prod 배포 시간 제한 (선택)
  syncWindows:
    - kind: deny
      schedule: '0 20 * * *'      # 20:00 (KST)
      duration: 10h               # 06:00까지 배포 금지
      timeZone: 'Asia/Seoul'
```

#### RBAC 설정

```yaml
# argocd-rbac-cm.yaml
policy.default: 'role:readonly'

policy.csv: |
  # SCP IAM 그룹 매핑
  g, scp-platform-admin, role:admin
  g, scp-infra-team, infra-team
  g, scp-platform-team, platform-team
  g, scp-dev-team, dev-team
  g, scp-readonly, role:readonly

roles:
  - name: infra-team
    policies:
      - p, infra-team, applications, get, infra/*, allow
      - p, infra-team, applications, sync, infra/*, allow
  
  - name: platform-team
    policies:
      - p, platform-team, applications, *, platform/*, allow
  
  - name: dev-team
    policies:
      - p, dev-team, applications, get, apps/dev-*, allow
      - p, dev-team, applications, sync, apps/dev-*, allow
```

## Dependencies

| 컴포넌트 | 경로 | 용도 |
|----------|------|------|
| Argo CD HA | `argocd/` | GitOps 제어 플레인 |
| GitLab | GitLab이 호스팅 (외부) | 소스 저장소 |
| Harbor | `harbor.scp.internal` | 컨테이너 이미지 + Helm 차트 |
| SCP IAM | SCP 콘솔 (외부) | OIDC/SAML 기반 SSO |
| Slack | Slack 워크스페이스 (외부) | 배포 알림 |
| cluster-services | `../cluster-services/` | 관리 클러스터 서비스 |
| environments | `../environments/` | 환경별 인프라 정의 |
| app-manifests | `../app-manifests/` | 비즈니스 애플리케이션 |

### 동기화 정책 요약

| 대상 | 자동 동기화 | 수동 승인 | Prune |
|------|-----------|---------|-------|
| dev 앱 | O | X | O |
| staging 앱 | O (v*.*.*-rc.* 태그) | X | O |
| prod 앱 | X | O | O |
| 클러스터 서비스 | O | X | O |
| 인프라 | dev/staging O, prod X | X | O |

---

**중요**: 모든 배포는 Git 리포지토리의 상태와 일치해야 합니다.
수동 kubectl 적용은 Argo CD 동기화로 되돌려집니다 (`prune: true`).

**참고 문서**: [README.md](./README.md)
