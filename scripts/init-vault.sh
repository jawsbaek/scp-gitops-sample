#!/usr/bin/env bash
# OpenBao/Vault 초기화 스크립트
# 사용법: make vault-init ENV=dev
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV="${ENV:-dev}"
VAULT_NAMESPACE="vault"
VAULT_POD="openbao-0"

log_info() { echo "[INFO] $*"; }
log_warn() { echo "[WARN] $*"; }
log_error() { echo "[ERROR] $*" >&2; }

# vault 명령 래퍼 (kubectl exec 경유)
vault_exec() {
  kubectl exec -n "${VAULT_NAMESPACE}" "${VAULT_POD}" -- vault "$@"
}

init_vault() {
  log_info "Vault 초기화 상태 확인"
  if vault_exec status 2>/dev/null | grep -q "Initialized.*true"; then
    log_warn "이미 초기화된 Vault. 건너뜁니다."
    return 0
  fi

  log_info "Vault 초기화 (key-shares=5, key-threshold=3)"
  vault_exec operator init \
    -key-shares=5 \
    -key-threshold=3 \
    -format=json > /tmp/vault-init-"${ENV}".json

  log_warn "===================================================="
  log_warn "Vault unseal key와 root token이 /tmp/vault-init-${ENV}.json에 저장됨"
  log_warn "이 파일을 즉시 안전한 곳에 백업하고 삭제하세요!"
  log_warn "TODO: SCP KMS로 unseal key 이전 (Vault Auto Unseal 설정)"
  log_warn "===================================================="
}

unseal_vault() {
  log_info "Vault unseal"
  if vault_exec status 2>/dev/null | grep -q "Sealed.*false"; then
    log_info "Vault가 이미 unsealed 상태입니다."
    return 0
  fi

  if [ ! -f "/tmp/vault-init-${ENV}.json" ]; then
    log_error "unseal key 파일 없음: /tmp/vault-init-${ENV}.json"
    return 1
  fi

  # threshold(3)만큼 unseal key 입력
  for i in 0 1 2; do
    local key
    key=$(jq -r ".unseal_keys_b64[${i}]" /tmp/vault-init-"${ENV}".json)
    vault_exec operator unseal "${key}"
  done
}

configure_kubernetes_auth() {
  log_info "Kubernetes auth method 설정"
  local root_token
  root_token=$(jq -r ".root_token" /tmp/vault-init-"${ENV}".json)

  export VAULT_TOKEN="${root_token}"

  # K8s auth method 활성화
  vault_exec auth enable kubernetes 2>/dev/null || log_warn "kubernetes auth 이미 활성화"

  # K8s API 서버 설정
  vault_exec write auth/kubernetes/config \
    kubernetes_host="https://kubernetes.default.svc.cluster.local" \
    disable_local_ca_jwt=false

  # 정책 및 역할 적용
  apply_vault_policies
}

apply_vault_policies() {
  log_info "Vault 정책 적용"
  local policy_dir="${SCRIPT_DIR}/../cluster-services/openbao"

  # KV v2 시크릿 엔진 활성화
  vault_exec secrets enable -path=scp kv-v2 2>/dev/null || log_warn "scp kv 이미 활성화"

  # 정책 파일 적용
  for policy_file in "${policy_dir}"/*.hcl; do
    local policy_name
    policy_name=$(basename "${policy_file}" .hcl | sed 's/vault-policy-//')
    log_info "정책 적용: ${policy_name}"
    vault_exec policy write "${policy_name}" - < "${policy_file}"
  done

  # Kubernetes 역할 적용
  kubectl apply -f "${policy_dir}/vault-auth-k8s.yaml"

  log_info "=== Vault 초기화 완료 ==="
}

main() {
  log_info "=== OpenBao/Vault 초기화 시작 (ENV=${ENV}) ==="
  init_vault
  unseal_vault
  configure_kubernetes_auth
}

main "$@"
