<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# storage

## Purpose

SCP SKE 클러스터의 StorageClass 기본값을 설정하고, VolumeSnapshotClass를 정의합니다.
SCP SKE 기본 NFS 대신 블록 스토리지를 기본값으로 변경하여 볼륨 확장 및 고성능 I/O를 지원합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `storageclasses.yaml` | NFS 기본값 해제 + `bs-sc` 기본 지정, 커스텀 StorageClass 정의 |
| `volume-snapshot-class.yaml` | VolumeSnapshot 클래스 정의 (DB 스냅샷 백업용) |
| `kustomization.yaml` | 리소스 묶음 |
| `README.md` | StorageClass 선택 가이드, 환경별 설정 |

## For AI Agents

### Working In This Directory

1. **StorageClass 선택**:
   - 일반 워크로드: `bs-sc` (블록 스토리지, 확장 가능)
   - DB/Vault/SigNoz: `scp-block-storage-retain` (데이터 보존)
   - 공유 파일: `nfs-subdir-external-sc` (NFS, ReadWriteMany)

2. **볼륨 확장**: PVC 용량 동적 확장:
   ```bash
   kubectl patch pvc {pvc명} -n {ns} \
     -p '{"spec":{"resources":{"requests":{"storage":"300Gi"}}}}'
   ```

3. **볼륨 스냅샷**: DB 백업 전 생성:
   ```yaml
   apiVersion: snapshot.storage.k8s.io/v1
   kind: VolumeSnapshot
   metadata:
     name: db-backup-20260402
     namespace: prod-apps
   spec:
     volumeSnapshotClassName: scp-snapshot-class
     source:
       persistentVolumeClaimName: umami-db-pvc
   ```

### Common Patterns

**StorageClass 구성**:
| 이름 | Provisioner | ReclaimPolicy | 확장 가능 |
|------|------------|---------------|----------|
| `nfs-subdir-external-sc` | NFS subdir | Delete | 불가 |
| `bs-sc` | Block Storage CSI | Delete | 가능 |
| `bs-sc-retain` | Block Storage CSI | Retain | 가능 |
| `scp-block-storage-retain` | (커스텀) | Retain | 가능 |

**환경별 PVC 크기**:
- dev: 작음 (테스트용)
- staging: 중간 (프로덕션 유사)
- prod: 큼 (고가용성)

## Dependencies

### Internal

- **monitoring/signoz**: ClickHouse PVC (`scp-block-storage-retain`)
- **openbao**: Vault 데이터 및 감사 로그 PVC
- **cnpg-clusters**: PostgreSQL 데이터 PVC

### External

- **SCP SKE**: 블록 스토리지 CSI 드라이버

## Service Integration Points

**PVC 할당**:
- 각 Deployment/StatefulSet의 volumeClaimTemplates에서 StorageClass 지정

**데이터 보존**:
- Retain 정책으로 PVC 삭제 후에도 데이터 유지

**백업**:
- VolumeSnapshot으로 특정 시점 스냅샷 생성

## Common Issues & Solutions

**PVC Pending 상태**
```bash
# PVC 이벤트 확인
kubectl describe pvc {pvc명} -n {ns}

# StorageClass 존재 여부 확인
kubectl get storageclass {이름}

# CSI 드라이버 설치 여부 확인
kubectl get pods -n kube-system | grep csi
```

**볼륨 확장 미적용**
```bash
# Pod 재시작 필요 시
kubectl rollout restart deployment/{이름} -n {ns}

# 확장 상태 확인
kubectl get pvc {pvc명} -n {ns} -o jsonpath='{.spec.resources.requests.storage}'
```

**NFS 마운트 오류**
```bash
# NFS 마운트 옵션 확인
kubectl describe pv {pv명}
# nfsvers=3, noresvport 설정 확인
```

**스토리지 I/O 성능 저하**
```bash
# PVC 사용률 확인
kubectl exec {pod} -n {ns} -- df -h /data

# 노드 디스크 I/O 확인
kubectl top nodes
```
