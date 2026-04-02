# ArgoCD 부트스트랩 리소스

Argo CD 초기 설치에 필요한 저장소 등록, OCI Helm 레지스트리 인증 시크릿을 관리합니다.
ArgoCD 자체 ConfigMap/RBAC 설정은 `gitops-control-plane/argocd/`에서 관리합니다.

## 디렉토리 구조

```
argocd/
├── kustomization.yaml          # Kustomize 리소스 목록
├── initial-repositories.yaml   # 초기 Git/Helm 저장소 등록
├── oci-helm-registry-secret.yaml   # Harbor OCI Helm 레지스트리 인증 Secret 템플릿
├── helm-values.yaml            # Helm 설치값 (dev/staging 공통)
└── helm-values-prod.yaml       # Helm 설치값 (prod HA 오버라이드)
```

## 파일별 역할

### kustomization.yaml

`initial-repositories.yaml`과 `oci-helm-registry-secret.yaml`을 포함합니다.
Helm values 파일은 `scripts/install-argocd.sh`에서 직접 참조합니다.

### initial-repositories.yaml

Argo CD가 처음 설치된 후 자동으로 등록할 Git/Helm 저장소 목록입니다.

- `https://git.example.com/platform/scp-gitops-gemini.git` — 메인 GitOps 저장소
- `https://registry.example.com/chartrepo/platform` — SCP 내부 Helm 차트 레지스트리

### oci-helm-registry-secret.yaml

Harbor OCI Helm 레지스트리 인증을 위한 Secret 템플릿입니다.
실제 자격증명은 `scripts/bootstrap-helm-charts.sh`에서 주입됩니다.

### helm-values.yaml (dev/staging 공통)

| 항목 | 값 | 설명 |
|------|-----|------|
| 이미지 | `registry.example.com/argoproj/argocd:v2.13.3` | SCP 내부 레지스트리 |
| Redis 이미지 | `registry.example.com/redis/redis:7.2.4-alpine` | SCP 내부 레지스트리 |
| server replicas | 1 | dev/staging 단일 인스턴스 |
| Dex (SSO) | 비활성화 | RBAC은 argocd-rbac-cm으로 관리 |
| TLS | `--insecure` | Istio Ambient Mesh에서 TLS 오프로드 |

### helm-values-prod.yaml (prod HA)

dev/staging 기본값을 상속하고 HA 관련 항목만 오버라이드합니다.

| 항목 | 값 |
|------|-----|
| server replicas | 2 |
| repoServer replicas | 2 |
| applicationSet replicas | 2 |
| Redis HA | 활성화 |

## 설치 방법

### 최초 설치 (부트스트랩)

```bash
# dev/staging 환경
helm upgrade --install argocd \
  registry.example.com/chartrepo/platform/argo-cd \
  --version 7.x.x \
  -n argocd --create-namespace \
  -f cluster-services/argocd/helm-values.yaml

# prod 환경 (HA)
helm upgrade --install argocd \
  registry.example.com/chartrepo/platform/argo-cd \
  --version 7.x.x \
  -n argocd --create-namespace \
  -f cluster-services/argocd/helm-values.yaml \
  -f cluster-services/argocd/helm-values-prod.yaml
```

### Kustomize 리소스 적용

```bash
# 초기 저장소 및 Secret 등록
kubectl apply -k cluster-services/argocd/
```

## 헬스 체크

```bash
# ArgoCD 파드 상태 확인
kubectl get pods -n argocd

# ArgoCD 서버 버전 확인
argocd version --server argocd.example.com

# 저장소 연결 상태 확인
argocd repo list

# 전체 Application 상태 확인
kubectl get applications -n argocd
```

## 주의사항

- Helm values 파일(`helm-values*.yaml`)은 `scripts/install-argocd.sh`에서 직접 참조하므로 경로 변경 시 스크립트도 함께 수정해야 합니다.
- ArgoCD ConfigMap(`argocd-cm.yaml`)과 RBAC(`argocd-rbac-cm.yaml`)은 `gitops-control-plane/argocd/`에서 관리합니다. Helm 설치 시 `configs.cm.create: false`, `configs.rbac.create: false`로 설정되어 있으므로 Helm이 해당 ConfigMap을 덮어쓰지 않습니다.
- 모든 이미지는 `registry.example.com` 전용 레지스트리를 사용해야 합니다.

## 관련 파일

- `gitops-control-plane/argocd/argocd-cm.yaml` — Argo CD 메인 설정 (저장소, SSO, 알림)
- `gitops-control-plane/argocd/argocd-rbac-cm.yaml` — RBAC 정책
- `gitops-control-plane/apps/app-of-apps.yaml` — App-of-Apps 루트 진입점
