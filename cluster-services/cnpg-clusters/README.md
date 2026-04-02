# cnpg-clusters (PostgreSQL 클러스터)

## 목적 및 역할

CNPG Operator로 관리되는 애플리케이션별 PostgreSQL 클러스터 정의입니다.
각 서브디렉토리는 독립된 DB 클러스터를 선언적으로 관리하며, 자격증명은 External Secrets Operator가 OpenBao에서 자동 주입합니다.

```
cnpg-clusters/
  ├── umami-db/           Umami 웹 분석 PostgreSQL
  ├── langraph-agent-db/  LangGraph AI Agent PostgreSQL
  └── itop-db/            iTop IT 관리 MariaDB (CNPG 미사용, StatefulSet)
```

> **참고**: `itop-db/`는 iTop이 MariaDB를 요구하므로 CloudNativePG 대신 StatefulSet(`statefulset.yaml`)으로 배포합니다.

## 클러스터별 파일 설명

### umami-db/

| 파일 | 설명 |
|------|------|
| `cluster.yaml` | CNPG Cluster 리소스 (PostgreSQL 클러스터 스펙) |
| `external-secret.yaml` | DB 자격증명 ExternalSecret (OpenBao에서 username/password 주입) |
| `kustomization.yaml` | 리소스 묶음 |

### langraph-agent-db/

| 파일 | 설명 |
|------|------|
| `cluster.yaml` | CNPG Cluster 리소스 |
| `external-secret.yaml` | DB 자격증명 ExternalSecret |
| `kustomization.yaml` | 리소스 묶음 |

### itop-db/

| 파일 | 설명 |
|------|------|
| `statefulset.yaml` | MariaDB 10.11 StatefulSet + Headless Service |
| `external-secret.yaml` | DB 자격증명 ExternalSecret |
| `kustomization.yaml` | 리소스 묶음 |
| `cluster.yaml` | 참고용 주석 파일 (CNPG 미사용 이유 설명) |

## 환경별 차이점

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| PostgreSQL 레플리카 | 1 | 2 | 3 (HA) |
| 스토리지 크기 | 20Gi | 50Gi | 200Gi |
| 백업 | 선택적 | 활성화 | 활성화 (WAL 연속 백업) |
| 자격증명 소스 | OpenBao dev 경로 | OpenBao staging 경로 | OpenBao prod 경로 |

## CNPG Cluster 배포 예시

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata:
  name: umami-db
  namespace: prod-apps
spec:
  instances: 3
  imageName: registry.example.com/cnpg/postgresql:16.4

  storage:
    storageClass: scp-block-storage-retain
    size: 200Gi

  bootstrap:
    initdb:
      database: umami
      owner: umami
      secret:
        name: umami-db-credentials   # ExternalSecret으로 자동 생성

  backup:
    retentionPolicy: "30d"
    barmanObjectStore:
      destinationPath: "s3://scp-db-backup/umami-db"
      endpointURL: "https://objectstorage.service.example.internal"
```

## 연동 컴포넌트

- **cnpg** (`cluster-services/cnpg/`): CNPG Operator (이 클러스터들을 관리)
- **External Secrets** (`cluster-services/secrets/`): `external-secret.yaml`을 통해 각 클러스터의 접속 자격증명을 OpenBao에서 자동 주입
- **network-policies** (`cluster-services/network-policies/`): `allow-cnpg.yaml`, `allow-umami.yaml`, `allow-langraph.yaml`, `allow-itop.yaml`로 각 DB 접근 제어
- **monitoring/signoz** (`cluster-services/monitoring/signoz/`): CNPG Operator의 PodMonitor를 통해 PostgreSQL 메트릭 수집

## 헬스 체크 및 검증 명령어

```bash
# 전체 CNPG 클러스터 상태 확인
kubectl get cluster -A

# 특정 클러스터 상세 정보
kubectl describe cluster umami-db -n prod-apps
kubectl describe cluster langraph-agent-db -n prod-apps

# 클러스터 Pod 상태 (Primary + Replica)
kubectl get pods -n prod-apps -l cnpg.io/cluster=umami-db

# Primary 노드 확인
kubectl get cluster umami-db -n prod-apps -o jsonpath='{.status.currentPrimary}'

# PostgreSQL 접속 테스트
kubectl exec -n prod-apps <umami-db-primary-pod> -- \
  psql -U umami -d umami -c "SELECT version();"

# 자격증명 Secret 확인
kubectl get secret umami-db-credentials -n prod-apps

# ExternalSecret 동기화 상태
kubectl get externalsecret -n prod-apps

# 백업 상태 확인
kubectl get backup -n prod-apps

# iTop MariaDB StatefulSet 상태
kubectl get statefulset -n prod-apps -l app=itop-db
kubectl get pods -n prod-apps -l app=itop-db
```

## 자주 발생하는 문제 해결

### 클러스터가 Healthy 상태가 아님

```bash
# 이벤트 및 조건 확인
kubectl describe cluster <이름> -n <네임스페이스>

# Pod 로그 확인
kubectl logs -n <네임스페이스> <클러스터명>-1 --tail=50
```

### DB 자격증명 Secret이 없음

ExternalSecret이 동기화되지 않은 경우입니다:

```bash
kubectl get externalsecret -n <네임스페이스>
kubectl describe externalsecret <이름> -n <네임스페이스>

# OpenBao에 해당 경로의 시크릿이 있는지 확인
# vault kv get scp/apps/<env>/database
```

### 스토리지 부족

CNPG 클러스터는 `scp-block-storage-retain` StorageClass를 사용하며, 볼륨 확장이 지원됩니다:

```bash
# 현재 PVC 용량 확인
kubectl get pvc -n <네임스페이스> -l cnpg.io/cluster=<클러스터명>

# 용량 확장
kubectl patch pvc <pvc명> -n <네임스페이스> \
  -p '{"spec":{"resources":{"requests":{"storage":"300Gi"}}}}'
```

### itop-db (MariaDB) 재시작 반복

```bash
kubectl describe pod -n prod-apps -l app=itop-db
kubectl logs -n prod-apps -l app=itop-db --previous
# readOnlyRootFilesystem 충돌 시 tmpDir 볼륨 마운트 설정 확인
```
