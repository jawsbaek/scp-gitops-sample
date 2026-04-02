<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# cnpg

## Purpose

CloudNativePG Operator를 설치합니다.
Kubernetes 네이티브 PostgreSQL 클러스터를 선언적으로 관리하며, `cnpg-clusters/` 디렉토리의 DB 인스턴스를 제어합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `helm-values.yaml` | CNPG Operator 공통 설정 (2 replicas, Prometheus 모니터링) |
| `helm-values-dev.yaml` | dev 오버라이드 (1 replica, 리소스 최소화) |
| `kustomization.yaml` | OCI Helm 차트 참조 + ArgoCD Application |
| `argocd-application.yaml` | ArgoCD Application 정의 (Sync Wave -2) |
| `README.md` | 헬스체크 및 트러블슈팅 |

## For AI Agents

### Working In This Directory

1. **Operator 버전 업데이트**: `kustomization.yaml`에서:
   ```yaml
   releases:
     - name: cloudnative-pg
       chart: oci://harbor.scp.internal/chartrepo/cnpg
       version: 0.27.1  # 업데이트
   ```

2. **리소스 조정**: `helm-values.yaml`에서 Operator 레플리카 또는 리소스 변경

3. **모니터링 활성화**: Prometheus ServiceMonitor 확인
   - `podMonitorEnabled: true` (기본값)

### Common Patterns

**환경별 구성**:
- dev: 1 Operator replica, 최소 리소스
- staging/prod: 2~3 replicas, 표준 리소스

**CRD 설치**:
- `installCRDs: true` 항상 활성화

**네임스페이스**:
- Operator 배포 네임스페이스: `cnpg-system` (자동)

## Dependencies

### Internal

- **cnpg-clusters**: CNPG Operator가 관리하는 실제 PostgreSQL 인스턴스
- **storage**: PostgreSQL 데이터 저장용 `scp-block-storage-retain` StorageClass
- **secrets**: External Secrets Operator가 DB 자격증명 주입
- **monitoring**: Prometheus 메트릭 수집 (PodMonitor)

### External

- **Harbor**: CNPG Operator 이미지 (cloudnative-pg:1.28.1)

## Service Integration Points

**DB 클러스터 생성**:
- CNPG Operator가 Cluster CRD 감시하여 PostgreSQL Pod 자동 배포

**모니터링**:
- PodMonitor로 Operator 메트릭 노출
- SigNoz에서 자동 수집

**스토리지**:
- 모든 DB Pod이 `scp-block-storage-retain` 사용

## Common Issues & Solutions

**Operator Pod 시작 실패**
```bash
kubectl logs -n cnpg-system -l app.kubernetes.io/name=cloudnative-pg
# readOnlyRootFilesystem 관련 오류 시 harbor 이미지 버전 확인
```

**Cluster CRD 없음**
```bash
kubectl get crd clusters.postgresql.cnpg.io
# 없으면 Operator 재배포로 CRD 자동 설치
```

**노드 스케줄링 실패**
```bash
# platform 노드 풀 레이블/테인트 확인
kubectl get nodes --show-labels | grep kr-west1
```
