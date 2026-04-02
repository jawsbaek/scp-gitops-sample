<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# argocd-image-updater

## Purpose

ArgoCD Image Updater를 통해 컨테이너 이미지를 자동 업데이트합니다.
Harbor 레지스트리만 접근하도록 제한되며, 환경별로 다른 업데이트 전략을 사용합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `kustomization.yaml` | 리소스 목록 |
| `registries.yaml` | Harbor 레지스트리 설정 및 업데이트 전략 |

## For AI Agents

### Working In This Directory

1. **레지스트리 설정 수정**: `registries.yaml`에서:
   - Harbor API URL 및 인증 정보 검증
   - 자격증명은 External Secrets Operator가 OpenBao에서 주입

2. **업데이트 전략 설정**: ArgoCD Application 어노테이션으로 정의:
   ```yaml
   metadata:
     annotations:
       argocd-image-updater.argoproj.io/image-list: app=harbor.scp.internal/sample/app:~1.0
   ```
   - dev: `~1.0` (패치 버전 자동 업데이트)
   - staging: `^1.0` (마이너 버전 자동 업데이트)
   - prod: 수동 업데이트

### Common Patterns

**환경별 이미지 업데이트 전략**:
- **dev**: 자유로운 업데이트 (패치 버전 자동)
- **staging**: 제한된 업데이트 (마이너 버전 자동)
- **prod**: 수동 업데이트 (이미지 태그 직접 변경)

**자격증명 관리**:
- Secret 직접 커밋 금지
- OpenBao 경로: `scp/platform/harbor-robot-token`
- ExternalSecret으로 자동 주입

## Dependencies

### Internal

- **secrets**: External Secrets Operator가 Harbor 자격증명 주입
- **argocd**: Image Updater가 ArgoCD Application 패치

### External

- **Harbor**: 레지스트리 이미지 태그 조회 및 변경

## Service Integration Points

Image Updater는 ArgoCD 네임스페이스에서 실행되며, Application 어노테이션으로 제어됩니다.

## Common Issues & Solutions

**Harbor 자격증명 미동기**
- ExternalSecret 상태 확인: `kubectl get externalsecret -n argocd`
- OpenBao 경로 확인: `vault kv get scp/platform/harbor-robot-token`

**이미지 업데이트 미적용**
- Application 어노테이션 문법 검증
- Image Updater 로그 확인: `kubectl logs -n argocd -l app.kubernetes.io/name=argocd-image-updater`

**외부 레지스트리 접근 시도**
- `registries.yaml`에서 Harbor만 설정되어 있는지 확인
- 정책상 Harbor 전용 사용
