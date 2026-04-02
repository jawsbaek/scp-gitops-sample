<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# app-manifests/base/ — 공통 애플리케이션 템플릿

모든 Kubernetes 애플리케이션의 base 매니페스트를 정의합니다.
새로운 애플리케이션 작성 시 이 디렉토리를 참고하여 동일한 패턴으로 작성합니다.

## Purpose

- **표준화**: 모든 앱이 동일한 구조 (Deployment, Service, HPA, Rollout) 준수
- **보안 강제**: SecurityContext, 리소스 제한, 헬스 체크 필수 포함
- **재사용성**: 다른 앱 작성 시 base로 사용할 수 있는 템플릿

## Key Files

| 파일 | 설명 |
|------|------|
| `kustomization.yaml` | Kustomize 리소스 목록, 공통 레이블, 이미지 설정 |
| `deployment.yaml` | Pod 스펙 (보안 컨텍스트, 헬스 체크 포함) |
| `service.yaml` | ClusterIP 서비스 |
| `hpa.yaml` | HorizontalPodAutoscaler (CPU 기반 오토스케일) |
| `rollout.yaml` | Argo Rollouts (Canary 배포 설정) |
| `analysis-template.yaml` | Rollout 성공률 분석 (Prometheus 연동) |

## For AI Agents

### Working In This Directory

#### base 매니페스트 구조 이해

```yaml
# kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

# 포함할 리소스
resources:
  - deployment.yaml
  - service.yaml
  - hpa.yaml
  - rollout.yaml
  - analysis-template.yaml

# 모든 리소스에 자동 추가되는 레이블
commonLabels:
  app.kubernetes.io/name: sample-app      # 필수
  app.kubernetes.io/part-of: scp-gitops   # 필수
  team: platform                           # 필수
  managed-by: gitops                       # 필수

# 이미지 자동 교체 (overlay에서 덮어쓰기)
images:
  - name: harbor.scp.internal/sample/app
    newTag: "1.0.0"
```

#### 새 앱 작성 시 체크리스트

1. **base 디렉토리 생성**
   ```bash
   mkdir -p app-manifests/{app-name}/base
   mkdir -p app-manifests/{app-name}/overlays/{dev,staging,prod}
   ```

2. **deployment.yaml 필수 항목**
   - SecurityContext (Pod + Container 수준)
   - 리소스 요청/제한
   - 헬스 체크 (liveness + readiness)
   - 공통 레이블

3. **kustomization.yaml 필수 항목**
   - 리소스 목록
   - 공통 레이블
   - 이미지 설정 (Harbor 레지스트리)

4. **overlay 작성**
   - dev: 레플리카 1, 이미지 `x.y.z-dev.N`
   - staging: 레플리카 2, 이미지 `x.y.z-rc.N`
   - prod: 레플리카 3+, 이미지 `x.y.z`, PDB 추가

### Common Patterns

#### SecurityContext 필수 템플릿

```yaml
spec:
  template:
    spec:
      # Pod 수준 보안
      securityContext:
        runAsNonRoot: true
        runAsUser: 1000
        runAsGroup: 1000
        fsGroup: 1000
        seccompProfile:
          type: RuntimeDefault

      containers:
        - name: app
          # 컨테이너 수준 보안
          securityContext:
            runAsNonRoot: true
            runAsUser: 1000
            readOnlyRootFilesystem: true
            allowPrivilegeEscalation: false
            capabilities:
              drop: [ALL]

          # 리소스 제한 필수
          resources:
            requests:
              cpu: "100m"
              memory: "128Mi"
            limits:
              cpu: "500m"
              memory: "512Mi"

          # 헬스 체크 필수
          livenessProbe:
            httpGet:
              path: /healthz
              port: 8080
            initialDelaySeconds: 15
            periodSeconds: 20
            failureThreshold: 3

          readinessProbe:
            httpGet:
              path: /readyz
              port: 8080
            initialDelaySeconds: 5
            periodSeconds: 10
            failureThreshold: 3
```

#### 이미지 레지스트리 규칙

```yaml
# 올바른 패턴
image: harbor.scp.internal/my-team/my-app:v1.2.3

# 금지 패턴 ❌
image: docker.io/library/nginx:latest          # 외부 레지스트리
image: harbor.scp.internal/my-app:latest       # latest 태그
image: harbor.scp.internal/my-app:dev-latest   # floating 태그
```

#### HPA 설정 (오토스케일)

```yaml
# hpa.yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: sample-app
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: sample-app
  minReplicas: 1
  maxReplicas: 3  # dev에서는 작게, prod에서는 크게
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 70
```

#### Rollout (Canary 배포)

```yaml
# rollout.yaml
apiVersion: argoproj.io/v1alpha1
kind: Rollout
metadata:
  name: sample-app
spec:
  replicas: 3
  selector:
    matchLabels:
      app: sample-app
  template:
    # deployment.spec.template과 동일
  strategy:
    canary:
      steps:
        - setWeight: 25   # 25% 트래픽
        - pause: { duration: 5m }
        - setWeight: 50   # 50% 트래픽
        - pause: { duration: 5m }
        - setWeight: 75   # 75% 트래픽
      analysis:
        templates:
          - name: success-rate
            templateRef: success-rate  # analysis-template.yaml 참조
```

## Dependencies

**Kyverno** (`policies/kyverno/`) — base 내용이 정책 준수하는지 검증:
- `require-non-root-user` — runAsNonRoot: true
- `require-ro-rootfs` — readOnlyRootFilesystem: true
- `restrict-privilege-escalation` — allowPrivilegeEscalation: false
- `restrict-registries` — harbor.scp.internal 만 허용
- `require-labels` — 공통 레이블 강제
- `require-resource-limits` — resources.limits 필수

---

**참고**: 실제 앱 예시는 `itop/`, `langraph-agent/`, `umami/` 디렉토리 참조
