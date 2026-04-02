<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# argo-rollouts

## Purpose

Argo Rollouts는 Kubernetes 기본 Deployment보다 정교한 점진적 배포 전략(Canary, Blue-Green)을 지원합니다.
프로덕션 서비스의 무중단 배포 및 자동 롤백을 위해 사용합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `helm-values.yaml` | Argo Rollouts Helm 설정 (컨트롤러 + 대시보드) |
| `kustomization.yaml` | OCI Helm 차트 참조 (v1.7.2) |
| `README.md` | Rollout 리소스 예시, 헬스체크, 트러블슈팅 |

## For AI Agents

### Working In This Directory

1. **Helm Values 조정**: `helm-values.yaml`에서:
   - 컨트롤러 이미지 및 버전 업데이트
   - 대시보드 활성화 여부
   - 리소스 요청/제한 조정

2. **Canary 배포 설정**: 애플리케이션의 Rollout 리소스에서:
   ```yaml
   spec:
     strategy:
       canary:
         trafficRouting:
           istio:
             virtualService:
               name: my-app-vs
         steps:
           - setWeight: 10
           - pause: { duration: 5m }
           - setWeight: 50
           - pause: { duration: 5m }
           - setWeight: 100
   ```

3. **Blue-Green 배포** (prod 권장):
   ```yaml
   spec:
     strategy:
       blueGreen:
         activeService: my-app-active
         previewService: my-app-preview
         autoPromotionEnabled: false  # 수동 승인
   ```

### Common Patterns

**배포 전략별 특징**:
- **Canary**: 트래픽 점진적 전환, Istio VirtualService 활용
- **Blue-Green**: 신버전(Green) 준비 후 즉시 전환, 신속한 롤백

**자동 분석**:
- SigNoz 메트릭(성공률, 레이턴시) 기반 자동 롤백
- AnalysisTemplate으로 정책 정의

**환경별 설정**:
- dev: Canary (자동 프로모션)
- staging: Canary (단계적)
- prod: Blue-Green (수동 프로모션)

## Dependencies

### Internal

- **argocd**: Rollout 리소스를 GitOps로 배포
- **service-mesh**: Canary 배포 시 Istio VirtualService 가중치 자동 조정
- **monitoring/signoz**: AnalysisTemplate에서 메트릭 기반 판단

### External

- **Harbor**: Argo Rollouts 컨트롤러 이미지

## Service Integration Points

**Canary 배포**:
- VirtualService 가중치 자동 조정
- Envoy 트래픽 분산

**자동 분석**:
- SigNoz 메트릭 쿼리
- 실패 시 자동 롤백

**대시보드**:
- 배포 진행 상황 시각화
- 메트릭 및 로그 통합 보기

## Common Issues & Solutions

**Rollout Paused 상태 진행 안 됨**
```bash
# 현재 단계 및 일시정지 상태 확인
kubectl argo rollouts get rollout {name} -n {ns}

# 다음 단계로 수동 진행
kubectl argo rollouts promote {name} -n {ns}

# 전체 단계 스킵
kubectl argo rollouts promote {name} -n {ns} --full
```

**AnalysisRun 실패로 자동 롤백**
```bash
# AnalysisRun 상태 및 메트릭 결과 확인
kubectl get analysisrun -n {ns}
kubectl describe analysisrun {name} -n {ns}

# SigNoz에서 해당 시간대 메트릭 확인
# https://signoz.mgmt.scp.internal → Metrics
```

**VirtualService 가중치 미조정**
```bash
# VirtualService 존재 여부 확인
kubectl get virtualservice {name} -n {ns}

# Rollout과 VirtualService 이름 일치 확인
kubectl get rollout {name} -n {ns} -o yaml | grep virtualService
```

**Canary 진행률 속도 조정**
```yaml
# Rollout의 canary.steps에서 pause 시간 수정
- setWeight: 50
- pause: { duration: 10m }  # 기본 5m에서 변경
```

**대시보드 접근**
```bash
kubectl port-forward -n argo-rollouts svc/argo-rollouts-dashboard 3100:3100
# 브라우저: http://localhost:3100
```
