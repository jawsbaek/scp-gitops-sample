<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# app-manifests/ — Kubernetes 애플리케이션 매니페스트

Kustomize 기반의 base/overlay 패턴으로 환경별 Kubernetes 애플리케이션을 관리합니다.
Argo CD가 이 디렉토리의 매니페스트를 자동으로 동기화합니다.

## Purpose

- **환경별 관리**: base(공통) + overlays(환경 차이) 패턴으로 중복 제거
- **선언적 배포**: 모든 애플리케이션이 코드로 관리됨
- **보안 준수**: SecurityContext, 이미지 검증, 네트워크 정책 강제

## Key Files

| 파일 | 설명 |
|------|------|
| `base/` | 모든 앱의 공통 템플릿 (deployment, service, hpa, rollout 등) |
| `overlays/` | 환경별 설정 (dev, staging, prod) |
| `itop/` | iTop IT 운영 관리 포털 |
| `langraph-agent/` | LangGraph 기반 AI 에이전트 |
| `umami/` | Umami 웹 분석 플랫폼 |
| `KUSTOMIZE_PATTERNS.md` | Kustomize 패턴 가이드 |

## For AI Agents

### Working In This Directory

#### 새 애플리케이션 추가 절차

```bash
# 1단계: 디렉토리 생성
APP=my-new-app
mkdir -p app-manifests/${APP}/base
mkdir -p app-manifests/${APP}/overlays/{dev,staging,prod}

# 2단계: base/ 매니페스트 작성 (sample-app 참고)
# - kustomization.yaml
# - deployment.yaml (보안 컨텍스트 필수)
# - service.yaml
# - (선택) hpa.yaml, configmap.yaml, external-secret.yaml, networkpolicy.yaml

# 3단계: overlay 작성 (환경별 레플리카, 이미지 태그, 리소스 차이)

# 4단계: gitops-control-plane/apps/applicationset-apps.yaml 확인 (자동 감지)

# 5단계: Argo CD Application 상태 확인
argocd app list
```

#### 이미지 태그 업데이트

```bash
# 방법 1: Argo CD Image Updater (자동) — Application metadata에 설정
# 방법 2: kustomization.yaml 수정 (수동)
sed -i 's/newTag: .*/newTag: "1.2.3"/' \
  app-manifests/my-app/overlays/prod/kustomization.yaml

# 방법 3: 배포 후 자동 Kustomize 업데이트 (CI/CD)
```

#### 보안 체크리스트 (모든 Deployment에 필수)

- [ ] SecurityContext: `runAsNonRoot: true`
- [ ] SecurityContext: `readOnlyRootFilesystem: true`
- [ ] SecurityContext: `allowPrivilegeEscalation: false`
- [ ] 이미지 레지스트리: `harbor.scp.internal` 만
- [ ] 이미지 태그: 버전 고정 (latest/dev-latest 금지)
- [ ] 리소스 요청/제한: requests + limits 필수
- [ ] 헬스 체크: livenessProbe + readinessProbe
- [ ] 공통 레이블: `app.kubernetes.io/name`, `team`, `managed-by`

### Common Patterns

#### Kustomize base 구조

```yaml
# base/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

resources:
  - deployment.yaml
  - service.yaml
  - hpa.yaml

commonLabels:
  app.kubernetes.io/name: my-app
  app.kubernetes.io/part-of: scp-gitops
  team: <team-name>
  managed-by: gitops

images:
  - name: harbor.scp.internal/my-team/my-app
    newTag: "1.0.0"
```

#### Overlay 패턴 (환경별 차이)

```yaml
# overlays/dev/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

bases:
  - ../../base

namespace: my-app-dev

images:
  - name: harbor.scp.internal/my-team/my-app
    newTag: "1.0.0-dev.1"

replicas:
  - name: my-app
    count: 1

patches:
  - target:
      kind: Deployment
      name: my-app
    patch: |-
      - op: replace
        path: /spec/template/spec/containers/0/resources/limits/cpu
        value: "200m"
```

#### 이미지 태그 규칙

| 환경 | 패턴 | 예시 |
|------|------|------|
| dev | `x.y.z-dev.N` | `1.2.3-dev.5` |
| staging | `x.y.z-rc.N` | `1.2.3-rc.1` |
| prod | `x.y.z` | `1.2.3` |

#### 비밀값 관리 (ExternalSecret)

```yaml
# base/external-secret.yaml
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: my-app-secrets
spec:
  refreshInterval: 5m
  secretStoreRef:
    name: cluster-secret-store
    kind: ClusterSecretStore
  target:
    name: my-app-secrets
    creationPolicy: Owner
  data:
    - secretKey: db_password
      remoteRef:
        key: secret/data/dev/db/my-app
        property: password
```

## Dependencies

| 컴포넌트 | 경로 | 용도 |
|----------|------|------|
| Argo CD | `gitops-control-plane/argocd/` | 매니페스트 자동 동기화 |
| ApplicationSet | `gitops-control-plane/apps/applicationset-apps.yaml` | 환경별 Application 자동 생성 |
| Kyverno | `policies/kyverno/` | 배포 정책 강제 (SecurityContext, 이미지 검증) |
| OPA | `policies/opa/` | 런타임 정책 |
| OpenBao | `cluster-services/openbao/` | 비밀값 저장소 (ESO 연동) |
| External Secrets Operator | `cluster-services/external-secrets/` | Vault → K8s 시크릿 동기화 |

### Argo CD 동기화 정책

| 환경 | 동기화 방식 | 트리거 | 응답 시간 |
|------|-----------|--------|---------|
| dev | 자동 | main 브랜치 Push | 즉시 |
| staging | 자동 | v*.*.*-rc.* 태그 | 즉시 |
| prod | 수동 | v*.*.* 태그 | 수동 승인 후 |

---

**참고 문서**:
- [KUSTOMIZE_PATTERNS.md](./KUSTOMIZE_PATTERNS.md) — Kustomize 심화 가이드
- [base/README.md](./base/README.md) — 샘플 앱 템플릿 설명
- [overlays/README.md](./overlays/README.md) — 환경별 overlay 예시
