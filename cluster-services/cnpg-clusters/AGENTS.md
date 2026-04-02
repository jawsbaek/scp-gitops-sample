<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# cnpg-clusters

## Purpose

CNPG Operator로 관리되는 애플리케이션별 PostgreSQL 클러스터 정의입니다.
각 서브디렉토리는 독립된 DB 클러스터를 선언적으로 관리합니다.
자격증명은 External Secrets Operator가 OpenBao에서 자동 주입합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `umami-db/cluster.yaml` | Umami 웹 분석 PostgreSQL |
| `umami-db/external-secret.yaml` | Umami DB 자격증명 |
| `langraph-agent-db/cluster.yaml` | LangGraph AI Agent PostgreSQL |
| `langraph-agent-db/external-secret.yaml` | LangGraph DB 자격증명 |
| `itop-db/statefulset.yaml` | iTop IT 관리 MariaDB (CNPG 미사용) |
| `itop-db/external-secret.yaml` | iTop DB 자격증명 |
| `README.md` | 클러스터 배포 예시 및 헬스체크 |

## For AI Agents

### Working In This Directory

1. **새 클러스터 추가**: 새 서브디렉토리 생성:
   ```bash
   mkdir -p cluster-services/cnpg-clusters/{my-db}/{base,overlays}
   ```

2. **Cluster 리소스 생성**: `cluster.yaml`에서:
   - 레플리카 수 (dev:1, staging:2, prod:3)
   - 이미지: `harbor.scp.internal/cnpg/postgresql:16.4`
   - 스토리지: `scp-block-storage-retain`, 크기 설정
   - Bootstrap 데이터베이스 및 소유자 설정

3. **ExternalSecret 생성**: OpenBao 경로 지정:
   ```yaml
   secretKey: password
   remoteRef:
     key: scp/apps/{env}/database
   ```

### Common Patterns

**CNPG Cluster 최소 구성**:
- instances: 클러스터 레플리카 수
- imageName: PostgreSQL 이미지
- storageClass: 항상 `scp-block-storage-retain`
- bootstrap.initdb: 초기 DB, owner, secret 참조

**iTop MariaDB (CNPG 미사용)**:
- MariaDB 10.11 StatefulSet
- `/tmp` 임시 디렉토리 마운트 (readOnlyRootFilesystem 우회)

**백업 설정** (prod):
- S3 barmanObjectStore
- WAL 연속 백업
- 30일 보존

## Dependencies

### Internal

- **cnpg**: CNPG Operator (이 클러스터들을 관리)
- **secrets**: ExternalSecret으로 OpenBao에서 자격증명 자동 주입
- **network-policies**: `allow-cnpg.yaml`, `allow-umami.yaml`, `allow-langraph.yaml` 등
- **storage**: `scp-block-storage-retain` StorageClass
- **monitoring**: CNPG PodMonitor로 메트릭 수집

### External

- **SCP Object Storage**: DB 백업 저장소 (prod)
- **OpenBao**: 자격증명 저장소

## Service Integration Points

**DB 접근**:
- ExternalSecret이 자격증명 Secret 생성
- 애플리케이션 Pod가 Secret을 환경 변수로 참조

**모니터링**:
- CNPG가 노출하는 Prometheus 메트릭
- SigNoz에서 자동 수집

**네트워크 정책**:
- 각 앱 네임스페이스가 해당 DB에만 접근 가능

## Common Issues & Solutions

**Cluster Healthy 상태 미달**
```bash
kubectl describe cluster {name} -n {ns}
kubectl logs -n {ns} {cluster-name}-1 --tail=50
```

**ExternalSecret 미동기**
```bash
kubectl get externalsecret -n {ns}
kubectl describe externalsecret {name} -n {ns}

# OpenBao 경로 확인
# vault kv get scp/apps/{env}/database
```

**스토리지 용량 초과**
```bash
# PVC 용량 확장
kubectl patch pvc {pvc명} -n {ns} \
  -p '{"spec":{"resources":{"requests":{"storage":"300Gi"}}}}'
```

**iTop-db (MariaDB) 재시작 반복**
```bash
kubectl logs -n {ns} -l app=itop-db --previous
# readOnlyRootFilesystem 충돌 시 tmpDir 볼륨 마운트 설정 확인
```
