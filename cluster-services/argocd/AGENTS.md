<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# argocd

## Purpose

Argo CD 부트스트랩 리소스를 관리합니다.
초기 저장소 등록, OCI Helm 레지스트리 인증 시크릿, Helm 설치값을 정의합니다.
ArgoCD 자체 ConfigMap/RBAC 설정은 `gitops-control-plane/argocd/`에서 별도 관리합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `kustomization.yaml` | 초기 리소스 목록 |
| `initial-repositories.yaml` | Git/Helm 저장소 자동 등록 |
| `oci-helm-registry-secret.yaml` | Harbor OCI Helm 레지스트리 인증 Secret |
| `helm-values.yaml` | dev/staging 공통 Helm Values |
| `helm-values-prod.yaml` | prod HA 오버라이드 |
| `README.md` | 설치 방법 및 헬스체크 명령어 |

## For AI Agents

### Working In This Directory

1. **Helm 설치값 수정**: `helm-values.yaml` 또는 `helm-values-prod.yaml`에서:
   - 이미지 버전 업데이트
   - 레플리카 수 조정
   - 리소스 요청/제한 변경

2. **저장소 추가**: `initial-repositories.yaml`에 새로운 repository 항목 추가:
   ```yaml
   - name: new-repo
     repo: https://example.com/repo
     type: git
   ```

3. **Secret 패칭**: `oci-helm-registry-secret.yaml`은 `scripts/bootstrap-helm-charts.sh`에서 실제 자격증명 주입

### Common Patterns

**이미지 소스**: 모든 이미지는 `harbor.scp.internal` 전용
- ArgoCD: `harbor.scp.internal/argoproj/argocd:v2.13.3`
- Redis: `harbor.scp.internal/redis/redis:7.2.4-alpine`

**환경별 설정**:
- dev/staging: 단일 레플리카, `--insecure` TLS
- prod: HA 구성, 2+ 레플리카, Redis HA

## Dependencies

### Internal

- **cert-manager**: ArgoCD 서버 TLS 인증서 (`argocd-server-tls`)
- **service-mesh**: Istio VirtualService로 UI 라우팅
- **network-policies**: ArgoCD 네임스페이스 트래픽 제어

### External

- **Harbor**: Helm 차트 레지스트리 (`oci://harbor.scp.internal/chartrepo/platform/argo-cd`)
- **GitLab**: 초기 저장소 (`https://gitlab.scp.internal/platform/scp-gitops-gemini.git`)
- **SCP IAM**: OIDC SSO (선택적, argocd-cm에서 설정)

## Service Integration Points

**ArgoCD Application 설치**:
```bash
helm upgrade --install argocd \
  oci://harbor.scp.internal/chartrepo/platform/argo-cd \
  -n argocd --create-namespace \
  -f cluster-services/argocd/helm-values.yaml \
  [-f cluster-services/argocd/helm-values-prod.yaml]
```

**리소스 적용**:
```bash
kubectl apply -k cluster-services/argocd/
```

## Common Issues & Solutions

**Helm 차트 풀 실패**
- Harbor OCI Helm 레지스트리 인증 시크릿 확인
- `oci-helm-registry-secret.yaml` 커밋 금지 (bootstrap 스크립트에서 주입)

**저장소 연결 실패**
- `argocd repo list` 로 상태 확인
- 네트워크/DNS/인증서 문제 검증

**TLS 오류**
- cert-manager가 `argocd-server-tls` 인증서를 발급했는지 확인
- `kubectl describe certificate argocd-server-tls -n argocd`
