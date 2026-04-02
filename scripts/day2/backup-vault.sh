#!/usr/bin/env bash
# Vault 스냅샷 백업 스크립트
# 사용법: make backup-vault ENV=dev
set -euo pipefail

ENV="${ENV:-dev}"
VAULT_NAMESPACE="vault"
VAULT_POD="openbao-0"
BACKUP_DIR="/tmp/vault-backups"
TIMESTAMP=$(date +%Y%m%d-%H%M%S)

echo "[INFO] Vault 백업 시작 (ENV=${ENV})"
mkdir -p "${BACKUP_DIR}"

# Vault 스냅샷 생성
kubectl exec -n "${VAULT_NAMESPACE}" "${VAULT_POD}" -- \
  vault operator raft snapshot save /tmp/vault-snapshot-"${TIMESTAMP}".snap

# 로컬로 복사
kubectl cp \
  "${VAULT_NAMESPACE}/${VAULT_POD}:/tmp/vault-snapshot-${TIMESTAMP}.snap" \
  "${BACKUP_DIR}/vault-snapshot-${ENV}-${TIMESTAMP}.snap"

echo "[INFO] 백업 저장: ${BACKUP_DIR}/vault-snapshot-${ENV}-${TIMESTAMP}.snap"
echo "[INFO] TODO: SCP Object Storage로 백업 파일 업로드 자동화 권장"

# 7일 이상 된 로컬 백업 정리
find "${BACKUP_DIR}" -name "*.snap" -mtime +7 -delete 2>/dev/null || true
echo "[INFO] Vault 백업 완료"
