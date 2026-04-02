# argo-rollouts

## 목적 및 역할

Argo Rollouts는 Kubernetes 기본 Deployment보다 정교한 점진적 배포 전략(Canary, Blue-Green)을 지원하는 컴포넌트입니다.
SCP GitOps 환경에서는 프로덕션 서비스의 무중단 배포 및 자동 롤백을 위해 사용합니다.

```
새 버전 배포 요청 (ArgoCD)
      │
      ▼
Argo Rollouts Controller
      │
      ├─▶ Canary 배포: 트래픽 10% → 50% → 100% (단계별 프로모션)
      │     └─▶ Istio VirtualService 가중치 자동 조정
      │
      └─▶ Blue-Green 배포: 신버전(Green) 준비 → 트래픽 전환 → 구버전(Blue) 제거
```

## 파일 설명

| 파일 | 설명 |
|------|------|
| `helm-values.yaml` | Argo Rollouts Helm 설정 (컨트롤러 + 대시보드, 이미지: `registry.example.com/argoproj/argo-rollouts:v1.7.2`) |
| `kustomization.yaml` | Helm Values를 참조하는 Kustomize 진입점 |

## helm-values.yaml 주요 설정

```yaml
controller:
  image:
    registry: registry.example.com
    repository: argoproj/argo-rollouts
    tag: "v1.7.2"

dashboard:
  enabled: true     # Argo Rollouts 전용 대시보드 활성화
  image:
    registry: registry.example.com
    repository: argoproj/kubectl-argo-rollouts
    tag: "v1.7.2"

resources:
  requests: { cpu: 100m, memory: 128Mi }
  limits:   { cpu: 500m, memory: 512Mi }
```

## 환경별 차이점

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| 배포 전략 | Canary (빠른 프로모션) | Canary (단계적) | Blue-Green 또는 Canary (수동 프로모션) |
| 자동 프로모션 | 가능 | 가능 | 수동 승인 필수 |
| 분석 템플릿 | 선택적 | 권장 | 필수 (SigNoz 메트릭 기반) |
| 대시보드 접근 | 내부망 | 내부망 | 내부망 (RBAC 제한) |

## Rollout 리소스 예시

### Canary 배포 (Istio 연동)

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Rollout
metadata:
  name: sample-app
  namespace: dev-apps
spec:
  replicas: 3
  strategy:
    canary:
      trafficRouting:
        istio:
          virtualService:
            name: sample-app-vs
            routes:
              - primary
      steps:
        - setWeight: 10
        - pause: { duration: 5m }
        - setWeight: 50
        - pause: { duration: 5m }
        - setWeight: 100
```

### Blue-Green 배포 (prod 권장)

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Rollout
metadata:
  name: sample-app
  namespace: prod-apps
spec:
  strategy:
    blueGreen:
      activeService: sample-app-active
      previewService: sample-app-preview
      autoPromotionEnabled: false   # prod: 수동 승인
```

## 연동 컴포넌트

- **ArgoCD** (`cluster-services/argocd/`): Rollout 리소스를 GitOps로 배포 및 동기화
- **Istio/service-mesh** (`cluster-services/service-mesh/`): Canary 배포 시 VirtualService 가중치 자동 조정
- **monitoring/signoz** (`cluster-services/monitoring/signoz/`): AnalysisTemplate에서 SigNoz 메트릭(성공률, 레이턴시)으로 자동 롤백 판단

## 헬스 체크 및 검증 명령어

```bash
# Argo Rollouts 컨트롤러 상태 확인
kubectl get pods -n argo-rollouts

# Rollout 상태 확인 (kubectl 플러그인 사용)
kubectl argo rollouts get rollout <이름> -n <네임스페이스>

# Rollout 목록 확인
kubectl get rollout -A

# 대시보드 접근 (포트 포워딩)
kubectl port-forward -n argo-rollouts svc/argo-rollouts-dashboard 3100:3100
# 브라우저: http://localhost:3100

# Canary 수동 프로모션 (다음 단계로 진행)
kubectl argo rollouts promote <이름> -n <네임스페이스>

# 롤백
kubectl argo rollouts undo <이름> -n <네임스페이스>
```

## 자주 발생하는 문제 해결

### Rollout이 Paused 상태에서 진행되지 않음

```bash
# 현재 단계 및 일시정지 이유 확인
kubectl argo rollouts get rollout <이름> -n <네임스페이스>

# 수동으로 다음 단계 진행
kubectl argo rollouts promote <이름> -n <네임스페이스>

# 즉시 완전 프로모션 (모든 단계 스킵)
kubectl argo rollouts promote <이름> -n <네임스페이스> --full
```

### AnalysisRun 실패로 자동 롤백

```bash
# AnalysisRun 상태 및 메트릭 결과 확인
kubectl get analysisrun -n <네임스페이스>
kubectl describe analysisrun <이름> -n <네임스페이스>

# SigNoz에서 해당 시간대 에러율 확인
# https://signoz.service.example.internal → Metrics → http_request_duration_seconds
```

### 이미지 버전 확인

현재 `registry.example.com`에 미러링된 Argo Rollouts 버전(`v1.7.2`)을 확인합니다:
```bash
# Harbor에서 태그 목록 확인
curl -s https://registry.example.com/v2/argoproj/argo-rollouts/tags/list
```
