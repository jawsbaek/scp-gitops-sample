# Kustomize 패턴 가이드

SCP GitOps 프로젝트에서 사용하는 Kustomize 패턴을 설명합니다.
실제 코드 예시는 `base/`와 각 앱의 `overlays/` 디렉토리를 참고하세요.

## 목차

1. [기본 구조: Base + Overlay](#1-기본-구조-base--overlay)
2. [이미지 태그 교체](#2-이미지-태그-교체)
3. [레플리카 수 조정](#3-레플리카-수-조정)
4. [환경변수 주입](#4-환경변수-주입)
5. [리소스 제한 조정](#5-리소스-제한-조정)
6. [리소스 추가 (prod 전용)](#6-리소스-추가-prod-전용)
7. [전략적 머지 패치 vs JSON 패치](#7-전략적-머지-패치-vs-json-패치)
8. [ConfigMap 병합](#8-configmap-병합)
9. [패치 파일 분리 (patches/)](#9-패치-파일-분리-patches)
10. [공통 레이블·어노테이션 추가](#10-공통-레이블어노테이션-추가)
11. [네임스페이스 지정](#11-네임스페이스-지정)
12. [자주 하는 실수](#12-자주-하는-실수)

---

## 1. 기본 구조: Base + Overlay

```
my-app/
├── base/                    # 환경 무관한 공통 설정
│   ├── kustomization.yaml
│   ├── deployment.yaml
│   └── service.yaml
└── overlays/
    ├── dev/                 # dev 전용 차이점
    │   └── kustomization.yaml
    ├── staging/
    │   └── kustomization.yaml
    └── prod/
        ├── kustomization.yaml
        └── pdb.yaml         # prod 전용 추가 리소스
```

**base/kustomization.yaml** — 리소스 목록과 공통 설정을 선언합니다.

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

resources:
  - deployment.yaml
  - service.yaml

commonLabels:
  app.kubernetes.io/name: my-app
  app.kubernetes.io/part-of: scp-gitops
  team: platform
  managed-by: gitops

images:
  - name: registry.example.com/my-team/my-app
    newTag: "1.0.0"

namespace: my-app
```

**overlays/dev/kustomization.yaml** — base를 상속하고 차이점만 선언합니다.

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

resources:
  - ../../base          # base 상속

namespace: my-app-dev  # 네임스페이스 재정의

commonLabels:
  environment: dev

images:
  - name: registry.example.com/my-team/my-app
    newTag: "1.0.0-dev.1"  # 이미지 태그만 교체
```

> **원칙:** base에는 prod 기준 설정을 두고, dev/staging overlay에서 리소스를 줄입니다.
> base를 직접 배포하지 않습니다. 항상 overlay를 통해 배포합니다.

---

## 2. 이미지 태그 교체

### 방법 A: kustomization.yaml images 필드 (권장)

```yaml
# overlays/prod/kustomization.yaml
images:
  - name: registry.example.com/my-team/my-app  # base의 이미지 이름과 정확히 일치해야 함
    newTag: "2.1.0"

  # 여러 이미지를 동시에 교체할 수 있음
  - name: registry.example.com/my-team/sidecar
    newTag: "1.5.2"
```

### 방법 B: 다이제스트 고정 (prod 권장 — immutable)

```yaml
images:
  - name: registry.example.com/my-team/my-app
    newTag: "2.1.0"
    digest: sha256:a1b2c3d4e5f6...  # 태그와 digest 함께 지정 가능
```

### 방법 C: 이미지 이름 변경 (레지스트리 교체)

```yaml
images:
  - name: registry.example.com/my-team/my-app  # 원본 이름 (base 기준)
    newName: registry.example.com/my-team/my-app-arm  # 새 이름으로 교체
    newTag: "2.1.0"
```

> **주의:** `images[].name`은 deployment.yaml의 `image:` 값과 태그를 제외한 이름이 정확히 일치해야 합니다.

---

## 3. 레플리카 수 조정

### JSON 패치 (인라인)

```yaml
# overlays/dev/kustomization.yaml
patches:
  - target:
      kind: Deployment
      name: my-app
    patch: |-
      - op: replace
        path: /spec/replicas
        value: 1
```

### 전략적 머지 패치 (인라인)

```yaml
patches:
  - target:
      kind: Deployment
      name: my-app
    patch: |-
      apiVersion: apps/v1
      kind: Deployment
      metadata:
        name: my-app
      spec:
        replicas: 1
```

### HPA 최솟값·최댓값 동시 조정

```yaml
patches:
  - target:
      kind: HorizontalPodAutoscaler
      name: my-app
    patch: |-
      - op: replace
        path: /spec/minReplicas
        value: 1
      - op: replace
        path: /spec/maxReplicas
        value: 3
```

---

## 4. 환경변수 주입

### ConfigMap을 통한 주입 (비밀 아닌 값)

```yaml
# base/kustomization.yaml
configMapGenerator:
  - name: my-app-config
    literals:
      - APP_ENV=base
      - LOG_LEVEL=info
      - DB_HOST=db.svc.cluster.local
    options:
      disableNameSuffixHash: true  # 이름에 해시 접미사 추가 안 함
```

overlay에서 값을 추가·변경합니다.

```yaml
# overlays/dev/kustomization.yaml
configMapGenerator:
  - name: my-app-config
    behavior: merge          # base ConfigMap에 병합 (replace: 완전 교체)
    literals:
      - APP_ENV=dev
      - LOG_LEVEL=debug      # base의 info를 debug로 덮어씀
```

### Secret을 통한 주입 (비밀값 — ExternalSecret 사용)

코드에 비밀값을 직접 쓰지 않습니다. ExternalSecret으로 Vault에서 가져옵니다.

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

Deployment에서 Secret 참조:

```yaml
env:
  - name: DB_PASSWORD
    valueFrom:
      secretKeyRef:
        name: my-app-secrets    # ExternalSecret의 target.name
        key: db_password        # ExternalSecret의 data[].secretKey
```

### 패치로 환경변수 추가

base에 없는 환경변수를 overlay에서 추가할 수 있습니다.

```yaml
# overlays/staging/kustomization.yaml
patches:
  - target:
      kind: Deployment
      name: my-app
    patch: |-
      - op: add
        path: /spec/template/spec/containers/0/env/-
        value:
          name: FEATURE_FLAG_NEW_UI
          value: "true"
```

---

## 5. 리소스 제한 조정

### 환경별 리소스 단계

```yaml
# overlays/dev/kustomization.yaml — 최소 사양 (비용 절약)
patches:
  - target:
      kind: Deployment
      name: my-app
    patch: |-
      - op: replace
        path: /spec/template/spec/containers/0/resources
        value:
          requests:
            cpu: "50m"
            memory: "64Mi"
          limits:
            cpu: "200m"
            memory: "256Mi"
```

```yaml
# overlays/prod/kustomization.yaml — 충분한 사양
patches:
  - target:
      kind: Deployment
      name: my-app
    patch: |-
      - op: replace
        path: /spec/template/spec/containers/0/resources
        value:
          requests:
            cpu: "200m"
            memory: "256Mi"
          limits:
            cpu: "1000m"
            memory: "1Gi"
```

> **주의:** `requests`와 `limits` 모두 지정해야 합니다. Kyverno `resource-limits` 정책이 누락 시 거부합니다.

---

## 6. 리소스 추가 (prod 전용)

prod overlay에서만 필요한 리소스를 추가합니다.

```yaml
# overlays/prod/kustomization.yaml
resources:
  - ../../base
  - pdb.yaml              # PodDisruptionBudget (prod 전용)
  - networkpolicy.yaml    # 더 엄격한 NetworkPolicy (prod 전용)
```

```yaml
# overlays/prod/pdb.yaml
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: my-app
spec:
  minAvailable: 2         # 최소 2개 Pod 항상 유지
  selector:
    matchLabels:
      app.kubernetes.io/name: my-app
```

### prod 전용 토폴로지 분산 강제

```yaml
# overlays/prod/kustomization.yaml
patches:
  - target:
      kind: Deployment
      name: my-app
    patch: |-
      - op: add
        path: /spec/template/spec/topologySpreadConstraints
        value:
          - maxSkew: 1
            topologyKey: kubernetes.io/hostname
            whenUnsatisfiable: DoNotSchedule
            labelSelector:
              matchLabels:
                app.kubernetes.io/name: my-app
          - maxSkew: 1
            topologyKey: topology.kubernetes.io/zone
            whenUnsatisfiable: ScheduleAnyway
            labelSelector:
              matchLabels:
                app.kubernetes.io/name: my-app
```

---

## 7. 전략적 머지 패치 vs JSON 패치

두 가지 패치 방식의 차이를 이해하고 상황에 맞게 선택합니다.

### JSON 패치 (RFC 6902) — 명시적 경로 조작

```yaml
patches:
  - target:
      kind: Deployment
      name: my-app
    patch: |-
      - op: replace         # replace: 기존 값 교체
        path: /spec/replicas
        value: 3
      - op: add             # add: 새 값 추가 (배열에 추가할 때는 /-  사용)
        path: /metadata/annotations/my-key
        value: "my-value"
      - op: remove          # remove: 필드 삭제
        path: /spec/template/spec/tolerations
```

**언제 사용:** 단일 필드 교체, 배열 원소 추가/삭제, 경로가 명확한 경우.

### 전략적 머지 패치 — 부분 오버라이드

```yaml
patches:
  - target:
      kind: Deployment
      name: my-app
    patch: |-
      apiVersion: apps/v1
      kind: Deployment
      metadata:
        name: my-app
      spec:
        replicas: 3
        template:
          spec:
            terminationGracePeriodSeconds: 60
```

**언제 사용:** 여러 필드를 한 번에 변경, 중첩 구조를 자연스럽게 표현할 때.

---

## 8. ConfigMap 병합

### behavior: merge — 키를 선택적으로 덮어쓰기

```yaml
# base/kustomization.yaml
configMapGenerator:
  - name: app-config
    literals:
      - LOG_LEVEL=info
      - DB_HOST=db.internal
      - TIMEOUT=30
```

```yaml
# overlays/dev/kustomization.yaml
configMapGenerator:
  - name: app-config
    behavior: merge        # 기존 키는 유지, 아래 키만 덮어씀
    literals:
      - LOG_LEVEL=debug    # info → debug
      - DEBUG_MODE=true    # 새 키 추가
# DB_HOST, TIMEOUT은 base 값 그대로 유지됨
```

### behavior: replace — 완전히 교체

```yaml
configMapGenerator:
  - name: app-config
    behavior: replace      # base의 모든 키를 무시하고 아래로 완전 교체
    literals:
      - LOG_LEVEL=debug
      - DB_HOST=dev-db.internal
      - TIMEOUT=10
      - DEBUG_MODE=true
```

---

## 9. 패치 파일 분리 (patches/)

패치 내용이 길거나 재사용할 경우 별도 파일로 분리합니다.

```
overlays/dev/
├── kustomization.yaml
└── patches/
    ├── replicas-dev.yaml
    └── resources-dev.yaml
```

```yaml
# overlays/dev/patches/replicas-dev.yaml
- op: replace
  path: /spec/replicas
  value: 1
```

```yaml
# overlays/dev/kustomization.yaml
patches:
  - path: patches/replicas-dev.yaml
    target:
      kind: Deployment
      name: my-app-api
  - path: patches/replicas-dev.yaml    # 같은 패치 파일을 여러 리소스에 적용
    target:
      kind: Deployment
      name: my-app-worker
```

---

## 10. 공통 레이블·어노테이션 추가

`commonLabels`와 `commonAnnotations`는 kustomization.yaml에 나열된 모든 리소스에 자동으로 추가됩니다.

```yaml
# overlays/prod/kustomization.yaml
commonLabels:
  environment: prod
  sla-tier: critical

commonAnnotations:
  deployment-tier: production
  team-contact: platform@company.com
```

> **주의:** `commonLabels`는 `selector`에도 추가됩니다. 이미 배포된 Deployment의 `selector`는 변경 불가합니다 (삭제 후 재생성 필요). overlay에서 `commonLabels`로 selector에 영향을 주는 레이블을 추가할 때 주의가 필요합니다.

---

## 11. 네임스페이스 지정

```yaml
# overlays/dev/kustomization.yaml
namespace: my-app-dev   # 모든 리소스의 namespace를 일괄 설정
```

ClusterScoped 리소스(ClusterRole, ClusterSecretStore 등)는 `namespace` 설정의 영향을 받지 않습니다.

---

## 12. 자주 하는 실수

### 실수 1: images[].name 불일치

```yaml
# base/deployment.yaml
image: registry.example.com/my-team/my-app:1.0.0

# overlays/dev/kustomization.yaml
images:
  - name: registry.example.com/my-team/my-app   # 태그(:1.0.0) 제외한 이름 — 올바름
    newTag: "1.0.0-dev.1"

  # 잘못된 예시:
  - name: registry.example.com/my-team/my-app:1.0.0  # 태그 포함하면 매칭 안 됨
```

### 실수 2: glob 패턴 사용

```yaml
# 잘못된 예시 (kustomize는 glob 미지원)
resources:
  - "*.yaml"

# 올바른 예시 — 파일을 명시적으로 나열
resources:
  - deployment.yaml
  - service.yaml
  - configmap.yaml
```

### 실수 3: base 직접 배포

```bash
# 잘못된 예시 — base를 직접 적용하면 namespace: default로 배포됨
kubectl apply -k app-manifests/my-app/base

# 올바른 예시 — 항상 overlay를 통해 적용
kubectl apply -k app-manifests/my-app/overlays/dev
```

### 실수 4: configMapGenerator에 disableNameSuffixHash 누락

ConfigMap 이름에 해시가 붙으면 Deployment의 `configMapKeyRef.name`과 불일치가 발생합니다.

```yaml
configMapGenerator:
  - name: app-config
    literals:
      - KEY=value
    options:
      disableNameSuffixHash: true  # 반드시 추가
```

### 실수 5: behavior 미지정으로 ConfigMap 중복

```yaml
# overlays/dev/kustomization.yaml
configMapGenerator:
  - name: app-config
    # behavior 없으면 base와 충돌 에러 발생
    behavior: merge   # merge 또는 replace 명시 필수
    literals:
      - LOG_LEVEL=debug
```

### 실수 6: latest 이미지 태그 사용

```yaml
# 잘못된 예시 — SCP 보안 정책 위반, Kyverno가 거부
images:
  - name: registry.example.com/my-team/my-app
    newTag: latest

# 올바른 예시 — 항상 명시적 버전 태그 사용
images:
  - name: registry.example.com/my-team/my-app
    newTag: "1.0.0-dev.1"
```

---

## 로컬 검증 명령

```bash
# kustomize 빌드 결과 미리 확인 (적용 전 반드시 실행)
kubectl kustomize app-manifests/my-app/overlays/dev

# 특정 리소스만 확인
kubectl kustomize app-manifests/my-app/overlays/prod | grep -A 10 "kind: Deployment"

# 실제 클러스터 적용 (dry-run)
kubectl apply -k app-manifests/my-app/overlays/dev --dry-run=server
```
