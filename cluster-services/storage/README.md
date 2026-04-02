# storage

## 목적 및 역할

SCP SKE 클러스터의 StorageClass 기본값을 설정하고, VolumeSnapshotClass를 정의합니다.
SCP SKE가 기본으로 제공하는 NFS StorageClass 대신 블록 스토리지(`bs-sc`)를 기본값으로 변경하여 볼륨 확장 및 고성능 I/O를 지원합니다.

```
SCP SKE 제공 StorageClass (사전 정의)
  ├── nfs-subdir-external-sc        (기본값 → 해제)  NFS, 볼륨 확장 불가
  ├── nfs-subdir-external-sc-retain                   NFS, 데이터 보존
  ├── bs-sc                         (기본값으로 변경) Block Storage, 볼륨 확장 가능
  └── bs-sc-retain                                    Block Storage, 데이터 보존

커스텀 StorageClass (이 디렉토리)
  └── scp-block-storage-retain      (DB/영구 데이터 전용)  Retain 정책
```

## 파일 설명

| 파일 | 설명 |
|------|------|
| `storageclasses.yaml` | NFS 기본값 해제 + `bs-sc`를 기본 StorageClass로 지정하는 패치 |
| `volume-snapshot-class.yaml` | VolumeSnapshot 클래스 정의 (DB 스냅샷 백업용) |
| `kustomization.yaml` | 리소스 묶음 |

## StorageClass 선택 가이드

| 워크로드 유형 | 권장 StorageClass | 이유 |
|--------------|-------------------|------|
| 일반 워크로드 (기본값) | `bs-sc` | 볼륨 확장 지원, 고성능 |
| DB, Vault, SigNoz (영구 보존) | `scp-block-storage-retain` 또는 `bs-sc-retain` | PVC 삭제 시 데이터 보존 |
| 공유 파일 (ReadWriteMany) | `nfs-subdir-external-sc` | NFS는 다중 마운트 지원 |
| 개발 임시 데이터 | `bs-sc` | 비용 효율 |

> SigNoz ClickHouse, OpenBao, CNPG PostgreSQL은 모두 `scp-block-storage-retain`을 사용합니다.

## SCP SKE 기본 StorageClass 목록

| 이름 | Provisioner | ReclaimPolicy | 볼륨 확장 | 마운트 옵션 |
|------|-------------|---------------|-----------|-------------|
| `nfs-subdir-external-sc` | NFS subdir | Delete | 불가 | nfsvers=3, noresvport |
| `nfs-subdir-external-sc-retain` | NFS subdir | Retain | 불가 | nfsvers=3, noresvport |
| `bs-sc` | Block Storage CSI | Delete | 가능 | — |
| `bs-sc-retain` | Block Storage CSI | Retain | 가능 | — |

## 환경별 차이점

모든 환경에서 동일한 StorageClass 구성을 사용합니다.
환경별 차이는 PVC 크기(각 컴포넌트의 Helm values에서 설정)로만 구분합니다.

| 컴포넌트 | dev | staging | prod |
|----------|-----|---------|------|
| SigNoz ClickHouse | 50Gi | 200Gi | 1Ti |
| OpenBao 데이터 | 10Gi | 50Gi | 50Gi |
| CNPG PostgreSQL | 20Gi | 50Gi | 200Gi |

## 연동 컴포넌트

- **monitoring/signoz** (`cluster-services/monitoring/signoz/`): ClickHouse에 `scp-block-storage-retain` 사용
- **openbao** (`cluster-services/openbao/`): Vault 데이터 및 감사 로그에 `scp-block-storage-retain` 사용
- **cnpg-clusters** (`cluster-services/cnpg-clusters/`): PostgreSQL 데이터에 `scp-block-storage-retain` 사용

## 헬스 체크 및 검증 명령어

```bash
# StorageClass 목록 및 기본값 확인 ((default) 표시 확인)
kubectl get storageclass

# PVC 상태 확인 (Bound이어야 함)
kubectl get pvc -A

# VolumeSnapshotClass 확인
kubectl get volumesnapshotclass

# 특정 PVC의 볼륨 확장 (bs-sc 계열만 가능)
kubectl patch pvc <pvc명> -n <네임스페이스> \
  -p '{"spec":{"resources":{"requests":{"storage":"100Gi"}}}}'

# 볼륨 스냅샷 생성 (DB 백업 전 사용)
kubectl apply -f - <<EOF
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshot
metadata:
  name: <스냅샷명>
  namespace: <네임스페이스>
spec:
  volumeSnapshotClassName: <VolumeSnapshotClass명>
  source:
    persistentVolumeClaimName: <pvc명>
EOF
```

## 자주 발생하는 문제 해결

### PVC가 Pending 상태

```bash
# PVC 이벤트 확인
kubectl describe pvc <pvc명> -n <네임스페이스>

# 지정한 StorageClass 존재 여부 확인
kubectl get storageclass <이름>

# 노드에 블록 스토리지 CSI 드라이버가 설치되어 있는지 확인
kubectl get pods -n kube-system | grep csi
```

### 볼륨 확장이 적용되지 않음

블록 스토리지는 확장 후 파일시스템 리사이즈가 자동으로 일어납니다.
Pod 재시작이 필요한 경우:

```bash
kubectl rollout restart deployment/<이름> -n <네임스페이스>
```

### NFS 마운트 오류

```bash
# NFS 마운트 옵션 확인
kubectl describe pv <pv명>
# nfsvers=3, noresvport 설정 확인
```
