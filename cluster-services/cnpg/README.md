# cnpg (CloudNativePG Operator)

## 목적 및 역할

CloudNativePG(CNPG)는 Kubernetes 네이티브 PostgreSQL 클러스터 오퍼레이터입니다.
SCP GitOps 환경에서는 애플리케이션용 PostgreSQL DB(umami-db, langraph-agent-db)를 Kubernetes 위에서 선언적으로 관리하기 위해 사용합니다.

> **주의**: iTop은 MariaDB를 사용하므로 CNPG 대상이 아닙니다. `cnpg-clusters/itop-db/`는 별도 StatefulSet으로 관리됩니다.

```
cnpg/ (CNPG Operator)                cnpg-clusters/ (PostgreSQL 클러스터)
  ├── cloudnative-pg Operator   ──▶   ├── umami-db/       (Umami 분석 DB)
  │   (registry.example.com)           └── langraph-agent-db/ (LangGraph AI DB)
  └── ArgoCD Application
```

## 파일 설명

| 파일 | 설명 |
|------|------|
| `helm-values.yaml` | CNPG Operator 공통 Helm Values (이미지: `registry.example.com/cnpg/cloudnative-pg:1.28.1`, 레플리카 2, Prometheus 모니터링 활성화) |
| `helm-values-dev.yaml` | dev 오버라이드 (레플리카 1, 리소스 최소화) |
| `kustomization.yaml` | Helm 차트(`oci://registry.example.com/chartrepo/cnpg v0.27.1`) + ArgoCD Application 참조 |
| `argocd-application.yaml` | CNPG Operator를 ArgoCD가 관리하는 Application 정의 |

## 환경별 차이점

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| Operator 레플리카 | 1 | 2 | 3 |
| 리소스 requests | 최소화 | 기본값 | 증가 |
| 모니터링 | 활성화 | 활성화 | 활성화 |
| 노드 풀 | platform | platform | platform |

## 보안 컨텍스트 (SCP 정책 준수)

```yaml
podSecurityContext:
  runAsNonRoot: true
  runAsUser: 1000
  fsGroup: 1000
  seccompProfile:
    type: RuntimeDefault

containerSecurityContext:
  runAsNonRoot: true
  allowPrivilegeEscalation: false
  readOnlyRootFilesystem: true
  capabilities:
    drop: [ALL]
```

## 연동 컴포넌트

- **cnpg-clusters** (`cluster-services/cnpg-clusters/`): CNPG Operator가 관리하는 실제 PostgreSQL 클러스터
- **External Secrets** (`cluster-services/secrets/`): DB 접속 자격증명을 OpenBao에서 ExternalSecret으로 주입
- **monitoring/signoz** (`cluster-services/monitoring/signoz/`): CNPG가 노출하는 Prometheus 메트릭을 SigNoz에서 수집 (`podMonitorEnabled: true`)
- **storage** (`cluster-services/storage/`): PostgreSQL 데이터 볼륨에 `scp-block-storage-retain` StorageClass 사용

## 헬스 체크 및 검증 명령어

```bash
# CNPG Operator Pod 상태 확인
kubectl get pods -n cnpg-system

# CNPG Operator 버전 확인
kubectl get deployment -n cnpg-system cloudnative-pg -o jsonpath='{.spec.template.spec.containers[0].image}'

# 관리되는 PostgreSQL 클러스터 목록
kubectl get cluster -A

# 클러스터 상태 상세 확인
kubectl describe cluster <클러스터명> -n <네임스페이스>

# CNPG Operator 로그
kubectl logs -n cnpg-system -l app.kubernetes.io/name=cloudnative-pg --tail=50

# Prometheus 메트릭 수집 확인
kubectl get podmonitor -A
```

## 자주 발생하는 문제 해결

### Cluster CRD가 없다는 오류

CNPG Operator가 설치되지 않은 경우입니다. `installCRDs: true`가 설정되어 있으므로 Operator 재배포 시 자동 설치됩니다.

```bash
# CRD 존재 여부 확인
kubectl get crd clusters.postgresql.cnpg.io
```

### Operator Pod가 시작되지 않음

```bash
kubectl logs -n cnpg-system -l app.kubernetes.io/name=cloudnative-pg
# readOnlyRootFilesystem 관련 오류 시 harbor 이미지 버전 확인
```

### 노드 스케줄링 실패

`nodeSelector: scp.skcc.com/region: kr-west1` 및 `tolerations`가 설정되어 있습니다.
platform 노드 풀에 해당 레이블/테인트가 있는지 확인합니다:

```bash
kubectl get nodes --show-labels | grep kr-west1
```
