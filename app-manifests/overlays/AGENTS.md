<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# app-manifests/overlays/ — 환경별 Kustomize Overlay

base 매니페스트를 상속받아 환경별(dev/staging/prod)로 차이점만 정의합니다.
Argo CD ApplicationSet이 이 구조를 자동으로 감지합니다.

## Purpose

- **환경 특성 반영**: 레플리카, 리소스, 이미지 태그 등 환경별 차이 적용
- **DRY 원칙**: base의 공통 부분 반복 제거
- **자동 감지**: 새 앱 추가 시 overlay 생성 → Argo CD 자동 Application 생성

## Key Files

| 디렉토리 | 설명 |
|---------|------|
| `dev/` | 개발 환경 overlay (레플리카 1, 이미지 `*-dev.N`, 최소 리소스) |
| `staging/` | 스테이징 환경 overlay (레플리카 2, 이미지 `*-rc.N`, prod와 유사 리소스) |
| `prod/` | 프로덕션 환경 overlay (레플리카 3+, 이미지 `x.y.z`, PDB, 토폴로지 분산) |

## For AI Agents

### Working In This Directory

#### Overlay 디렉토리 구조

```
overlays/
├── dev/
│   ├── kustomization.yaml      # dev 설정 오버레이
│   ├── patches/                # (선택) 특정 리소스 패치
│   └── networkpolicy.yaml      # dev 네트워크 정책
├── staging/
│   ├── kustomization.yaml
│   ├── patches/
│   └── networkpolicy.yaml
└── prod/
    ├── kustomization.yaml
    ├── pdb.yaml                # PodDisruptionBudget (prod만)
    ├── patches/
    └── networkpolicy.yaml
```

#### 새 앱의 overlay 작성

```bash
# 1단계: overlay/{env} 디렉토리 생성
mkdir -p app-manifests/{app-name}/overlays/{dev,staging,prod}

# 2단계: overlay/dev/kustomization.yaml 작성
# 3단계: overlay/staging/kustomization.yaml 작성
# 4단계: overlay/prod/kustomization.yaml + pdb.yaml 작성

# 5단계: Argo CD가 자동으로 감지 (applicationset-apps.yaml)
```

#### Overlay 검증

```bash
# Kustomize build로 최종 매니페스트 확인
cd app-manifests/{app-name}/overlays/dev
kustomize build .

# Argo CD 동기화 상태 확인
argocd app list | grep {app-name}
```

### Common Patterns

#### dev Overlay 템플릿

```yaml
# overlays/dev/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

bases:
  - ../../base

namespace: {app-name}-dev

commonLabels:
  environment: dev

images:
  - name: harbor.scp.internal/{team}/{app-name}
    newTag: "1.0.0-dev.1"

replicas:
  - name: {app-name}
    count: 1

patches:
  - target:
      kind: Deployment
      name: {app-name}
    patch: |-
      - op: replace
        path: /spec/template/spec/containers/0/resources/requests/cpu
        value: "50m"
      - op: replace
        path: /spec/template/spec/containers/0/resources/requests/memory
        value: "64Mi"
      - op: replace
        path: /spec/template/spec/containers/0/resources/limits/cpu
        value: "200m"
      - op: replace
        path: /spec/template/spec/containers/0/resources/limits/memory
        value: "256Mi"
```

#### staging Overlay 템플릿

```yaml
# overlays/staging/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

bases:
  - ../../base

namespace: {app-name}-staging

commonLabels:
  environment: staging

images:
  - name: harbor.scp.internal/{team}/{app-name}
    newTag: "1.0.0-rc.1"

replicas:
  - name: {app-name}
    count: 2

# prod와 동일한 리소스 설정
patches:
  - target:
      kind: Deployment
      name: {app-name}
    patch: |-
      - op: replace
        path: /spec/template/spec/containers/0/resources/requests/cpu
        value: "100m"
      - op: replace
        path: /spec/template/spec/containers/0/resources/limits/cpu
        value: "500m"
```

#### prod Overlay 템플릿

```yaml
# overlays/prod/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

bases:
  - ../../base

namespace: {app-name}

commonLabels:
  environment: prod

images:
  - name: harbor.scp.internal/{team}/{app-name}
    newTag: "1.0.0"
    # 권장: digest 사용 (immutable)
    # digest: sha256:abcdef1234567890...

replicas:
  - name: {app-name}
    count: 3

# PodDisruptionBudget 추가 (prod만)
resources:
  - pdb.yaml

# 토폴로지 분산, 리소스 증대
patches:
  - target:
      kind: Deployment
      name: {app-name}
    patch: |-
      - op: add
        path: /spec/template/spec/affinity
        value:
          podAntiAffinity:
            requiredDuringSchedulingIgnoredDuringExecution:
              - labelSelector:
                  matchExpressions:
                    - key: app
                      operator: In
                      values: [{app-name}]
                topologyKey: kubernetes.io/hostname
```

#### prod PodDisruptionBudget

```yaml
# overlays/prod/pdb.yaml
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: {app-name}
spec:
  minAvailable: 2  # 최소 2개 Pod 유지
  selector:
    matchLabels:
      app: {app-name}
```

#### 환경별 리소스 차이

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| 네임스페이스 | `{app-name}-dev` | `{app-name}-staging` | `{app-name}` |
| 레플리카 | 1 | 2 | 3+ |
| CPU request | 50m | 100m | 100m |
| CPU limit | 200m | 500m | 500m |
| Memory request | 64Mi | 128Mi | 128Mi |
| Memory limit | 256Mi | 512Mi | 512Mi |
| 이미지 태그 | `x.y.z-dev.N` | `x.y.z-rc.N` | `x.y.z` (or digest) |
| HPA maxReplicas | 3 | 6 | 20 |
| PDB | 없음 | 없음 | minAvailable: 2 |
| 토폴로지 분산 | 없음 | 없음 | 강제 (hostname + zone) |

#### 환경별 Vault 경로 (ExternalSecret)

```yaml
# overlays/prod/patches/external-secret-prod.yaml
- op: replace
  path: /spec/data/0/remoteRef/key
  value: secret/data/prod/db/{app-name}
```

#### 환경별 NetworkPolicy

```yaml
# overlays/dev/networkpolicy.yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: {app-name}
spec:
  podSelector:
    matchLabels:
      app: {app-name}
  policyTypes:
    - Ingress
    - Egress
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              name: {app-name}-dev
  egress:
    - to:
        - namespaceSelector: {}
    - to:
        - podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
```

## Dependencies

**ApplicationSet** (`gitops-control-plane/apps/applicationset-apps.yaml`):
```yaml
# Matrix Generator (Git × List) 자동 감지
- base: gitRepository
  generators:
    - git:
        directories:
          - path: app-manifests/overlays/*/
```

새 환경별 overlay 생성 → ApplicationSet이 자동으로 Application 생성

---

**중요 규칙**:
1. 항상 `bases: - ../../base` 포함
2. 환경 전용 리소스만 `resources:` 추가 (prod의 pdb.yaml 등)
3. 공통 부분은 base에, 차이점만 overlay에
4. 이미지 태그는 환경별 규칙 준수 (x.y.z-dev.N, x.y.z-rc.N, x.y.z)
