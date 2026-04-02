#!/usr/bin/env bash
# SCP SKE 클러스터 부트스트랩 오케스트레이터
# 사용법: make bootstrap ENV=dev
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV="${ENV:-dev}"

# shellcheck source=scripts/lib/prerequisites.sh
source "${SCRIPT_DIR}/lib/prerequisites.sh"
# shellcheck source=scripts/lib/ske-kubeconfig.sh
source "${SCRIPT_DIR}/lib/ske-kubeconfig.sh"

log_info() { echo "[INFO] $*"; }
log_error() { echo "[ERROR] $*" >&2; }

main() {
  log_info "=== SCP 클러스터 부트스트랩 시작 (ENV=${ENV}) ==="

  check_prerequisites
  setup_kubeconfig "${ENV}"

  log_info "--- 1단계: 네임스페이스 적용 ---"
  kubectl apply -k "${SCRIPT_DIR}/../cluster-services/namespaces/overlays/${ENV}"

  log_info "--- 2단계: StorageClass 적용 ---"
  kubectl apply -k "${SCRIPT_DIR}/../cluster-services/storage"

  log_info "--- 3단계: CoreDNS 커스터마이징 ---"
  kubectl apply -k "${SCRIPT_DIR}/../cluster-services/coredns"

  log_info "--- 4단계: ArgoCD 설치 (Phase 2로 위임) ---"
  log_info "ArgoCD 설치: make argocd-install ENV=${ENV}"

  log_info "=== 부트스트랩 완료 ==="
}

main "$@"
