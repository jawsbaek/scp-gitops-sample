<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# gitops-control-plane/argocd/ — Argo CD 설치 및 설정

Argo CD HA(고가용성) 설치 및 커스터마이징 설정입니다.
Kustomize를 통해 공식 HA 설치 매니페스트를 SCP 환경에 맞게 조정합니다.

## Purpose

- **GitOps 제어 플레인**: 모든 클러스터의 배포를 중앙에서 관리
- **HA 구성**: 이중화된 서버, 컨트롤러, Redis
- **SCP 최적화**: 이미지 교체, 리소스 제한, 레이블 추가

## Key Files

| 파일 | 설명 |
|------|------|
| `kustomization.yaml` | Kustomize 오버레이 (이미지 교체, 패치 적용) |
| `namespace.yaml` | argocd 네임스페이스 정의 |
| `argocd-cm.yaml` | 메인 ConfigMap (저장소, SSO, 알림 엔드포인트) |
| `argocd-rbac-cm.yaml` | RBAC 정책 및 역할 정의 |
| `argocd-notifications-cm.yaml` | 알림 템플릿 (Slack, Email) |
| `argocd-notifications-secret.yaml` | 알림 채널 토큰 (Slack 웹훅) |

## For AI Agents

### Working In This Directory

#### Argo CD 배포 상태 확인

```bash
# Pod 상태
kubectl get pods -n argocd
kubectl get pods -n argocd-notifications

# 로그 확인
kubectl logs -n argocd deployment/argocd-server --tail=100
kubectl logs -n argocd deployment/argocd-application-controller --tail=100
kubectl logs -n argocd-notifications deployment/argocd-notifications-controller --tail=100

# 리소스 사용량
kubectl top pods -n argocd
```

#### Argo CD 설정 편집

```bash
# 저장소, SSO, 알림 설정
kubectl edit cm argocd-cm -n argocd

# RBAC 정책 편집
kubectl edit cm argocd-rbac-cm -n argocd

# 알림 템플릿 편집
kubectl edit cm argocd-notifications-cm -n argocd

# 알림 채널 토큰 편집 (민감정보)
kubectl edit secret argocd-notifications-secret -n argocd

# 변경 후 Pod 재시작 (설정 적용)
kubectl rollout restart deployment/argocd-server -n argocd
kubectl rollout restart statefulset/argocd-application-controller -n argocd
```

#### Argo CD 비밀번호 초기화

```bash
# 초기 admin 비밀번호 확인
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath="{.data.password}" | base64 -d

# 비밀번호 변경
argocd account update-password --account admin --current-password <old> --new-password <new>
```

### Common Patterns

#### argocd-cm.yaml (메인 설정)

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: argocd-cm
  namespace: argocd
data:
  # Argo CD 서버 URL
  url: https://argocd.mgmt.scp.internal

  # 재조정 주기
  timeout.reconciliation: "180s"

  # Git 저장소 설정
  repositories: |
    - url: https://gitlab.scp.internal/platform/scp-gitops-gemini.git
      type: git
      name: scp-gitops-main
      usernameSecret:
        name: argocd-repo-secret
        key: username
      passwordSecret:
        name: argocd-repo-secret
        key: password

  # Harbor Helm 레지스트리
  repositories.helm: |
    - url: https://harbor.scp.internal/chartrepo/platform
      type: helm
      name: scp-helm-registry
      usernameSecret:
        name: argocd-helm-secret
        key: username
      passwordSecret:
        name: argocd-helm-secret
        key: password

  # SSO (OIDC/SCP IAM)
  oidc.config: |
    name: SCP IAM
    issuer: https://iam.scp.internal/realms/scp
    clientID: argocd
    clientSecret: $argocd-oidc-secret:client-secret
    requestedScopes:
      - openid
      - profile
      - email
      - groups
```

#### argocd-rbac-cm.yaml (권한 관리)

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: argocd-rbac-cm
  namespace: argocd
data:
  policy.default: 'role:readonly'

  policy.csv: |
    # SCP IAM 그룹 매핑
    g, scp-platform-admin, role:admin
    g, scp-infra-team, infra-team
    g, scp-platform-team, platform-team
    g, scp-dev-team, dev-team
    g, scp-readonly, role:readonly

  # 커스텀 역할 정의
  roles:
    - name: infra-team
      policies:
        - p, infra-team, applications, get, infra/*, allow
        - p, infra-team, applications, sync, infra/*, allow
        - p, infra-team, applications, override, infra/*, allow

    - name: platform-team
      policies:
        - p, platform-team, applications, *, platform/*, allow
        - p, platform-team, repositories, *, platform/*, allow

    - name: dev-team
      policies:
        - p, dev-team, applications, get, apps/dev-*, allow
        - p, dev-team, applications, sync, apps/dev-*, allow
        - p, dev-team, applications, override, apps/dev-*, allow
```

#### argocd-notifications-cm.yaml (알림 템플릿)

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: argocd-notifications-cm
  namespace: argocd-notifications
data:
  # Slack 채널 설정
  service.slack: |
    token: $argocd-notifications-secret:slack-token

  # 알림 템플릿
  template.app-sync-failed: |
    message: |
      {{if eq .app.status.operationState.phase "Failed"}}
        Application {{.app.metadata.name}} failed to sync!
      {{end}}
    slack:
      attachments: |
        [{
          "color": "#E96D76",
          "title": "{{ .app.metadata.name }}",
          "title_link": "{{ .context.argocdUrl }}/applications/{{ .app.metadata.name }}",
          "fields": [
            {"title": "Sync Status", "value": "{{.app.status.syncStatus.status}}", "short": true},
            {"title": "Repository", "value": "{{.app.spec.source.repoURL}}", "short": true},
            {"title": "Revision", "value": "{{.app.status.sync.revision}}", "short": true}
          ]
        }]

  trigger.on-sync-failed: |
    - when: app.status.operationState.phase in ['Error', 'Failed']
      oncePer: app.status.operationState.finishedAt
      send: [app-sync-failed]
```

#### Kustomization 오버레이

```yaml
# kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

namespace: argocd

# 공식 HA 설치 매니페스트 (원격)
bases:
  - github.com/argoproj/argo-cd//manifests/ha?ref=v2.10.0

# 이미지 교체 (Harbor로)
images:
  - name: quay.io/argoproj/argocd
    newName: harbor.scp.internal/argoproj/argocd
    newTag: v2.10.0

# 리소스 제한 추가
patches:
  - target:
      kind: Deployment
      name: argocd-server
    patch: |-
      - op: add
        path: /spec/template/spec/containers/0/resources/limits
        value:
          cpu: "2"
          memory: "2Gi"
      - op: add
        path: /spec/template/spec/containers/0/resources/requests
        value:
          cpu: "500m"
          memory: "512Mi"

# 공통 레이블
commonLabels:
  team: platform
  environment: management
  managed-by: gitops
```

## Dependencies

| 컴포넌트 | 경로 | 역할 |
|----------|------|------|
| Projects | `../projects/` | AppProject 정의 (infra, platform, apps) |
| ApplicationSet | `../apps/` | 자동 Application 생성 |
| GitLab | 외부 | 소스 저장소 |
| Harbor | `harbor.scp.internal` | 컨테이너 이미지, Helm 차트 |
| SCP IAM | SCP 콘솔 | OIDC/SAML 기반 SSO |
| Slack | 외부 | 배포 알림 |
| Notifications Controller | `argocd-notifications` 네임스페이스 | 알림 발송 |

### 설치 및 설정 순서

1. **namespace 생성**: `namespace.yaml` 적용
2. **Kustomize 빌드**: 이미지 교체, 패치 적용
3. **ConfigMap 적용**: 저장소, SSO, RBAC, 알림 설정
4. **Secret 생성**: GitLab 토큰, Slack 웹훅 등
5. **Pod 재시작**: 설정 적용 확인
6. **초기 접근**: admin 비밀번호로 로그인
7. **저장소 동기화**: GitLab 저장소 정상 연동 확인

---

**참고**: Argo CD 전체 설정은 [../README.md](../README.md) 참조
