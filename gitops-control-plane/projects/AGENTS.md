<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# gitops-control-plane/projects/ — Argo CD AppProject 정의

AppProject는 Argo CD의 권한 및 정책을 정의하는 단위입니다.
소스 저장소, 배포 대상 클러스터, RBAC, 배포 시간대 등을 제어합니다.

## Purpose

- **권한 격리**: 프로젝트별로 접근 가능한 저장소/클러스터 제한
- **정책 강제**: 배포 시간, 동기화 방식, 리소스 화이트리스트 제어
- **팀별 관리**: infra/platform/apps 팀별 독립적 권한

## Key Files

| 파일 | 설명 |
|------|------|
| `infra-project.yaml` | 인프라 AppProject (environments/* 배포) |
| `platform-project.yaml` | 플랫폼 AppProject (cluster-services/* 배포) |
| `apps-project.yaml` | 애플리케이션 AppProject (app-manifests/* 배포) |

## For AI Agents

### Working In This Directory

#### AppProject 상태 확인

```bash
# AppProject 목록
kubectl get appproject -n argocd

# 특정 프로젝트 상세
kubectl describe appproject infra -n argocd
kubectl describe appproject platform -n argocd
kubectl describe appproject apps -n argocd

# Application이 프로젝트에 속해 있는지 확인
argocd app list | grep " infra"
argocd app list | grep " platform"
argocd app list | grep " apps"
```

#### AppProject 권한 편집

```bash
# infra 프로젝트 편집 (배포 클러스터, 저장소 경로 수정)
kubectl edit appproject infra -n argocd

# platform 프로젝트 편집
kubectl edit appproject platform -n argocd

# apps 프로젝트 편집
kubectl edit appproject apps -n argocd
```

#### AppProject 정책 확인

```bash
# 특정 프로젝트의 동기화 정책 확인
kubectl get appproject infra -n argocd -o yaml | grep -A 10 "syncWindows"

# prod 환경 배포 금지 시간대 확인
kubectl get appproject apps -n argocd -o yaml | grep -A 15 "syncWindows"
```

### Common Patterns

#### infra-project.yaml (인프라)

```yaml
apiVersion: argoproj.io/v1alpha1
kind: AppProject
metadata:
  name: infra
  namespace: argocd
spec:
  # 소스 저장소: 환경별 인프라 정의
  sourceRepos:
    - 'https://gitlab.scp.internal/platform/scp-gitops-gemini.git'

  # 배포 대상: 환경별 SKE 클러스터
  destinations:
    - namespace: '*'
      server: 'https://ske-dev.scp.internal'
    - namespace: '*'
      server: 'https://ske-staging.scp.internal'
    - namespace: '*'
      server: 'https://ske-prod.scp.internal'

  # 클러스터 리소스 (VPC, 클러스터 등) 화이트리스트
  clusterResourceWhitelist:
    - group: '*'
      kind: '*'

  # 트래픽 관리 (dev/staging 자동, prod 수동)
  # (sync-wave 정책은 argocd-cm.yaml에 정의)
```

#### platform-project.yaml (플랫폼 서비스)

```yaml
apiVersion: argoproj.io/v1alpha1
kind: AppProject
metadata:
  name: platform
  namespace: argocd
spec:
  # 소스 저장소: 클러스터 서비스
  sourceRepos:
    - 'https://gitlab.scp.internal/platform/scp-gitops-gemini.git'
    - 'https://harbor.scp.internal/chartrepo/platform'  # Helm 차트

  # 배포 대상: 모든 클러스터의 모든 네임스페이스
  destinations:
    - namespace: '*'
      server: 'https://kubernetes.default.svc'

  # 클러스터 리소스 허용 (네임스페이스, RBAC 등)
  clusterResourceWhitelist:
    - group: '*'
      kind: '*'

  # Argo CD, Istio, Cert-Manager, OpenBao 등
  # 모든 서비스 자동 동기화

  # 배포 시간 제한: prod 운영 시간외 금지
  syncWindows:
    - kind: deny
      schedule: '0 20 * * *'          # 20:00 (KST)
      duration: 10h                   # 06:00까지 배포 금지
      timeZone: 'Asia/Seoul'
```

#### apps-project.yaml (비즈니스 애플리케이션)

```yaml
apiVersion: argoproj.io/v1alpha1
kind: AppProject
metadata:
  name: apps
  namespace: argocd
spec:
  # 소스 저장소: 애플리케이션 매니페스트
  sourceRepos:
    - 'https://gitlab.scp.internal/platform/scp-gitops-gemini.git'

  # 배포 대상: 환경별 SKE 클러스터
  destinations:
    - namespace: '*'
      server: 'https://ske-dev.scp.internal'
    - namespace: '*'
      server: 'https://ske-staging.scp.internal'
    - namespace: '*'
      server: 'https://ske-prod.scp.internal'

  # 네임스페이스 리소스만 허용 (클러스터 리소스 제한)
  namespaceResourceBlacklist:
    - group: ''
      kind: Namespace

  # 배포 시간 제한: prod 운영 시간외 금지
  syncWindows:
    - kind: deny
      schedule: '0 20 * * *'          # 20:00 (KST)
      duration: 10h                   # 06:00까지 배포 금지
      timeZone: 'Asia/Seoul'
```

#### AppProject 필드 설명

| 필드 | 설명 |
|------|------|
| `sourceRepos` | 접근 가능한 Git 저장소 (와일드카드 지원) |
| `destinations` | 배포 가능한 클러스터/네임스페이스 |
| `clusterResourceWhitelist` | 클러스터 리소스 허용 목록 (VPC, IAM 등) |
| `clusterResourceBlacklist` | 클러스터 리소스 금지 목록 |
| `namespaceResourceBlacklist` | 네임스페이스 리소스 금지 (보안) |
| `syncWindows` | 배포 가능/불가 시간대 |
| `orphanedResources` | 고아 리소스 처리 (warn/delete) |

#### SyncWindow (배포 시간대)

```yaml
# prod 환경: 운영 시간외 배포 금지
syncWindows:
  - kind: deny               # 배포 금지
    schedule: '0 20 * * *'   # 매일 20:00 시작
    duration: 10h            # 10시간 지속 (06:00 종료)
    timeZone: 'Asia/Seoul'

  - kind: allow              # 배포 허용 (선택사항)
    schedule: '0 6 * * 1-5'  # 평일 06:00
    duration: 14h            # 20:00까지 허용
    timeZone: 'Asia/Seoul'
```

## Dependencies

| 컴포넌트 | 경로 | 역할 |
|----------|------|------|
| RBAC ConfigMap | `../argocd/argocd-rbac-cm.yaml` | 프로젝트별 역할 매핑 |
| Application | `../apps/` | 프로젝트에 속할 Application |
| ApplicationSet | `../apps/` | 프로젝트 자동 할당 |
| GitLab | 외부 | 소스 저장소 |
| SKE Cluster | 외부 | 배포 대상 클러스터 |

### 프로젝트별 특징

| 프로젝트 | 소스 | 대상 | 리소스 | 동기화 |
|---------|------|------|--------|--------|
| infra | environments/* | ske-dev/staging/prod | 클러스터 리소스 | dev/staging 자동, prod 수동 |
| platform | cluster-services/* | 모든 클러스터 | 모든 리소스 | 자동 |
| apps | app-manifests/* | ske-dev/staging/prod | 네임스페이스 리소스 | dev/staging 자동, prod 수동 |

---

**중요**: 새로운 Application 추가 시 올바른 `project` 필드 지정 필수.
잘못된 프로젝트 지정 시 배포 권한 거부 발생.

**참고**: AppProject 전체 설정은 [../README.md](../README.md) 참조
