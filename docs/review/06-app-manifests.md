# 리뷰 #6: 애플리케이션 매니페스트 개선사항

> **범위**: `app-manifests/base/`, `app-manifests/overlays/{dev,staging,prod}/`
> **발견일**: 2026-03-04
> **심각도 분포**: CRITICAL 1건 / HIGH 1건 / MEDIUM 3건

---

## 학습 포인트

Kustomize 기반 오버레이 구조를 이해합니다.

```
app-manifests/
├── base/                        # 공통 기본 설정
│   ├── kustomization.yaml
│   ├── deployment.yaml          # Deployment (1 replica, 기본 리소스)
│   ├── service.yaml             # Service (ClusterIP)
│   └── hpa.yaml                 # HorizontalPodAutoscaler
└── overlays/
    ├── dev/
    │   └── kustomization.yaml   # namespace: dev, 1 replica, 최소 리소스
    ├── staging/
    │   └── kustomization.yaml   # namespace: staging, 2 replicas
    └── prod/
        ├── kustomization.yaml   # namespace: prod, 3 replicas, 고사양
        ├── pdb.yaml             # PodDisruptionBudget (prod 전용)
        └── networkpolicy.yaml   # NetworkPolicy (prod 전용)
```

### Kustomize 적용 순서

```
base/deployment.yaml
  ↓ overlays/prod/kustomization.yaml 패치
  ├── replicas: 1 → 3
  ├── resources: 100m/128Mi → 200m/256Mi
  ├── terminationGracePeriodSeconds: 30 → 60
  └── topologySpreadConstraints 추가
  ↓ commonLabels/commonAnnotations 추가
  └── 최종 매니페스트
```

---

## CRITICAL-01: 프로덕션 이미지가 뮤터블 태그 사용

**파일**: `app-manifests/overlays/prod/kustomization.yaml:24-28`

### 현재 코드

```yaml
images:
  - name: registry.example.com/sample/app
    newTag: "1.0.0"
    # 프로덕션은 immutable 태그 또는 다이제스트 사용 권장:
    # digest: sha256:abc123...
```

### 문제점

태그 `1.0.0`은 **뮤터블(mutable)**입니다. 누군가 동일 태그로 다른 이미지를 Harbor에 push하면:

```
시점 A: "1.0.0" → 검증된 코드 v1.0.0
시점 B: "1.0.0" → 버그가 있는 코드 (동일 태그로 덮어씀)
시점 C: Pod 재시작 → 시점 B의 이미지가 pull됨 (의도하지 않은 변경)
```

### 학습: 이미지 태그 vs 다이제스트

| 방식 | 예시 | 불변성 |
|------|------|--------|
| **태그** | `registry.example.com/app:1.0.0` | 덮어쓸 수 있음 |
| **다이제스트** | `registry.example.com/app@sha256:a1b2c3...` | 불변 |
| **태그+다이제스트** | `registry.example.com/app:1.0.0@sha256:a1b2c3...` | 불변 + 가독성 |

### 수정 방법

```yaml
images:
  - name: registry.example.com/sample/app
    newTag: "1.0.0"
    digest: sha256:a1b2c3d4e5f6...   # CI/CD에서 자동 설정
```

CI/CD 파이프라인에서 이미지 빌드 후 다이제스트를 자동으로 kustomization.yaml에 기록:
```bash
# CI 예시
DIGEST=$(crane digest registry.example.com/sample/app:1.0.0)
cd app-manifests/overlays/prod
kustomize edit set image registry.example.com/sample/app@${DIGEST}
```

---

## HIGH-01: NetworkPolicy에 모니터링 시스템 이그레스 누락

**파일**: `app-manifests/overlays/prod/networkpolicy.yaml:45-66`

### 현재 Egress 규칙

```yaml
egress:
  # 1. DNS (UDP/TCP 53)
  - ports:
      - protocol: UDP
        port: 53
      - protocol: TCP
        port: 53

  # 2. 데이터베이스 (TCP 5444)
  - to:
      - podSelector:
          matchLabels:
            app.kubernetes.io/component: database
    ports:
      - protocol: TCP
        port: 5444

  # 3. 외부 HTTPS (TCP 443)
  - ports:
      - protocol: TCP
        port: 443
```

### 누락된 규칙

| 대상 | 포트 | 용도 |
|------|------|------|
| monitoring 네임스페이스 | 4317/4318 (OTLP) | 트레이스/메트릭 전송 |
| monitoring 네임스페이스 | 9090 (Prometheus) | 내부 pushgateway |
| logging 네임스페이스 | 514 (syslog) | 로그 전송 |

### 문제점

앱이 OTEL Collector로 트레이스/메트릭을 보내려면 4317(gRPC) 또는 4318(HTTP) 포트로의 이그레스가 필요합니다. 현재 이 규칙이 없어 **옵저버빌리티 데이터가 전송되지 않습니다**.

### 학습: NetworkPolicy 작성 원칙

```yaml
# 최소 권한 원칙: 필요한 것만 허용
egress:
  # DNS는 항상 필요
  - ports: [{protocol: UDP, port: 53}]

  # 앱이 통신하는 대상만 허용
  - to:
      - namespaceSelector:
          matchLabels:
            kubernetes.io/metadata.name: monitoring
    ports:
      - protocol: TCP
        port: 4317   # OTLP gRPC
      - protocol: TCP
        port: 4318   # OTLP HTTP
```

### 수정 방법

```yaml
  # OTEL Collector로 트레이스/메트릭 전송 허용
  - to:
      - namespaceSelector:
          matchLabels:
            kubernetes.io/metadata.name: monitoring
      podSelector:
          matchLabels:
            app.kubernetes.io/name: otel-collector
    ports:
      - protocol: TCP
        port: 4317
      - protocol: TCP
        port: 4318
```

---

## MEDIUM-01: nodeAffinity 리전명이 다른 곳과 불일치

**파일**: `app-manifests/base/deployment.yaml:52-61`

### 현재 코드

```yaml
affinity:
  nodeAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
      nodeSelectorTerms:
        - matchExpressions:
            - key: topology.kubernetes.io/region
              operator: In
              values:
                - kr-west-2    # ← CLAUDE.md: KR-1
                - kr-east-1    # ← CLAUDE.md: KR-2
```

### 리전명 불일치 전체 현황 (프로젝트 전체)

| 위치 | 리전명 | 형식 |
|------|--------|------|
| CLAUDE.md | `KR-1`, `KR-2` | 공식 |
| Terraform 모듈 | `KR-1` (기본값) | 공식과 일치 |
| OPA data-sovereignty.rego | `kr-central-1`, `kr-central-2` | 불일치 |
| **deployment.yaml** | `kr-west-2`, `kr-east-1` | **완전히 다른 리전** |

### 문제점

노드의 `topology.kubernetes.io/region` 레이블 값이 `KR-1`이면, 이 nodeAffinity 조건과 매칭되지 않아 **Pod가 스케줄링되지 않습니다** (Pending 상태).

반대로, 노드 레이블이 `kr-west-2`라면 CLAUDE.md의 KR-1/KR-2 정책과 무관한 리전에서 실행됩니다.

### 학습: `requiredDuringScheduling` vs `preferredDuringScheduling`

```yaml
# required: 조건에 맞는 노드가 없으면 → Pod Pending (배포 실패)
requiredDuringSchedulingIgnoredDuringExecution:

# preferred: 조건에 맞는 노드를 선호하되, 없으면 다른 노드에 배포
preferredDuringSchedulingIgnoredDuringExecution:
```

현재 `required`를 사용하므로, 리전명이 틀리면 **즉시 배포 실패**입니다.

---

## MEDIUM-02: Prod 오버레이에 Kyverno 필수 레이블 누락

**파일**: `app-manifests/overlays/prod/kustomization.yaml:13-21`

### 현재 코드

```yaml
commonLabels:
  environment: prod

commonAnnotations:
  environment: prod
  deployment-tier: production
  sla-tier: critical
```

### Kyverno 필수 레이블 (require-labels.yaml)

```yaml
# 필수: app, team, environment
pattern:
  metadata:
    labels:
      app: "?*"
      team: "?*"
      environment: "?*"
```

### 분석

- `environment: prod` → 있음 (commonLabels로)
- `app` → `app.kubernetes.io/name: sample-app`이 base에 있지만, Kyverno가 `app` 키를 요구하는지 `app.kubernetes.io/name`을 요구하는지에 따라 다름
- `team` → **없음!**

### 학습: Kustomize `commonLabels`의 작동 방식

```yaml
commonLabels:
  environment: prod
```

이 설정은 **모든 리소스**의 `metadata.labels`에 `environment: prod`를 추가합니다. Deployment, Service, Pod 등 모든 하위 리소스에 적용됩니다.

주의: `commonLabels`는 selector에도 추가되므로, 기존 리소스에 나중에 추가하면 **selector 불일치로 업데이트 실패**할 수 있습니다.

---

## MEDIUM-03: TopologySpreadConstraints의 maxSkew 설정 검토

**파일**: `app-manifests/overlays/prod/kustomization.yaml:104-118`

### 현재 코드

```yaml
topologySpreadConstraints:
  - maxSkew: 1
    topologyKey: kubernetes.io/hostname
    whenUnsatisfiable: DoNotSchedule       # 불가능하면 스케줄링 중단
    labelSelector:
      matchLabels:
        app.kubernetes.io/name: sample-app
  - maxSkew: 1
    topologyKey: topology.kubernetes.io/zone
    whenUnsatisfiable: ScheduleAnyway      # 불가능하면 최선 노력
```

### 동작 분석

3 replicas, 2 zones, 3 nodes일 때:

```
Zone A (node1, node2):  2 pods  ← maxSkew=1 위반!
Zone B (node3):         1 pod
```

hostname 기준 maxSkew=1 + DoNotSchedule이면:
```
node1: 1 pod
node2: 1 pod
node3: 1 pod  → 모든 노드에 1개씩 → OK
```

하지만 **노드가 2개뿐이면**:
```
node1: 2 pods ← maxSkew=1 위반, DoNotSchedule
node2: 1 pod
→ 3번째 Pod가 Pending 상태!
```

### 학습: TopologySpreadConstraints 설계

```yaml
# 더 유연한 설정 (2노드에서도 동작)
- maxSkew: 2                              # 노드 간 차이를 2까지 허용
  topologyKey: kubernetes.io/hostname
  whenUnsatisfiable: ScheduleAnyway       # 불가능해도 최선 노력
```

프로덕션에서 노드 수가 충분하다면 현재 설정도 괜찮지만, 노드 축소(scale-in) 시 Pod가 Pending 상태에 빠질 수 있습니다.

---

## 잘 한 점

### SecurityContext (base/deployment.yaml:40-46, 150-157)

```yaml
# Pod 레벨
securityContext:
  runAsNonRoot: true
  runAsUser: 1000
  runAsGroup: 1000
  fsGroup: 1000
  seccompProfile:
    type: RuntimeDefault

# 컨테이너 레벨
securityContext:
  allowPrivilegeEscalation: false
  readOnlyRootFilesystem: true
  runAsNonRoot: true
  runAsUser: 1000
  capabilities:
    drop: [ALL]
```

CLAUDE.md의 모든 요구사항을 충족합니다. Pod 레벨과 컨테이너 레벨 모두 설정한 것이 좋은 점입니다.

### Probe 구성 (base/deployment.yaml:122-147)

```yaml
livenessProbe:    # 15초 후 시작, 20초 주기
readinessProbe:   # 5초 후 시작, 10초 주기
startupProbe:     # 10초 후 시작, 5초 주기, 30회 실패까지 (150초)
```

**startupProbe를 활용한 것이 좋습니다.** 느린 시작 앱에서 livenessProbe가 조기에 Pod를 죽이는 문제를 방지합니다. startupProbe가 성공할 때까지 livenessProbe가 비활성화됩니다.

### PDB 설정 (overlays/prod/pdb.yaml)

```yaml
minAvailable: 2   # 3 replicas 중 2개는 항상 유지
```

롤링 업데이트나 노드 drain 시 최소 2개 Pod가 유지됩니다.

### 이미지 출처

```yaml
image: registry.example.com/sample/app:1.0.0
imagePullSecrets:
  - name: scp-registry-secret
```

내부 Harbor 레지스트리 사용 + 이미지 풀 시크릿 설정이 올바릅니다.

---

## 전체 프로젝트 리뷰 요약

6개 문서에서 발견한 전체 이슈:

| 문서 | CRITICAL | HIGH | MEDIUM | 합계 |
|------|:--------:|:----:|:------:|:----:|
| [01-terraform-iac](./01-terraform-iac.md) | 3 | 2 | 3 | 8 |
| [02-gitops-control-plane](./02-gitops-control-plane.md) | 2 | 2 | 2 | 6 |
| [03-cluster-services](./03-cluster-services.md) | 0 | 3 | 3 | 6 |
| [04-policy-as-code](./04-policy-as-code.md) | 4 | 2 | 2 | 8 |
| [05-cicd-automation](./05-cicd-automation.md) | 2 | 2 | 3 | 7 |
| [06-app-manifests](./06-app-manifests.md) | 1 | 1 | 3 | 5 |
| **합계** | **12** | **12** | **16** | **40** |

### 수정 우선순위 TOP 5

1. **SKE/VPC에 prevent_destroy 추가** — 인프라 보호 (01번 문서)
2. **ApplicationSet YAML 들여쓰기 수정** — 앱 배포 작동 (02번 문서)
3. **OPA 레지스트리 검증 + 리전명 수정** — 정책 실효성 (04번 문서)
4. **OPA 테스트 파일 작성** — CI/CD 실효성 (05번 문서)
5. **Prod 이미지 다이제스트 사용** — 배포 불변성 (06번 문서)
