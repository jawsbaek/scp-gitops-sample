#!/usr/bin/env bash
# ArgoCD Helm 설치 스크립트
# 사용법: make argocd-install ENV=dev
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV="${ENV:-dev}"
ARGOCD_VERSION="${ARGOCD_VERSION:-7.7.5}"
ARGOCD_NAMESPACE="argocd"

log_info() { echo "[INFO] $*"; }
log_error() { echo "[ERROR] $*" >&2; }

main() {
  log_info "=== ArgoCD 설치 시작 (ENV=${ENV}, chart=${ARGOCD_VERSION}) ==="

  # 네임스페이스 확인 (Phase 1에서 생성됨)
  if ! kubectl get ns "${ARGOCD_NAMESPACE}" &>/dev/null; then
    log_info "argocd 네임스페이스 생성"
    kubectl create ns "${ARGOCD_NAMESPACE}"
  fi

  # GitLab 저장소 접근 Secret (환경변수에서 읽음)
  log_info "GitLab 저장소 Secret 설정"
  kubectl -n "${ARGOCD_NAMESPACE}" create secret generic argocd-repo-gitlab \
    --from-literal=type=git \
    --from-literal=url="https://git.example.com/platform/scp-gitops-gemini.git" \
    --from-literal=username="${GITLAB_USER:-argocd}" \
    --from-literal=password="${GITLAB_TOKEN:?GITLAB_TOKEN 환경변수 필요}" \
    --dry-run=client -o yaml | kubectl apply -f -

  # Helm repo 추가
  helm repo add argo https://argoproj.github.io/argo-helm 2>/dev/null || true
  helm repo update

  # values 파일 선택 (prod는 HA 설정)
  local values_file="${SCRIPT_DIR}/../cluster-services/argocd/helm-values.yaml"
  if [ "${ENV}" = "prod" ]; then
    values_file="${SCRIPT_DIR}/../cluster-services/argocd/helm-values-prod.yaml"
  fi

  # Helm 설치/업그레이드
  helm upgrade --install argocd argo/argo-cd \
    --namespace "${ARGOCD_NAMESPACE}" \
    --version "${ARGOCD_VERSION}" \
    --values "${values_file}" \
    --wait --timeout 10m

  # App-of-Apps 루트 Application 적용
  log_info "App-of-Apps 루트 Application 적용"
  kubectl apply -f "${SCRIPT_DIR}/../gitops-control-plane/apps/app-of-apps.yaml"

  log_info "=== ArgoCD 설치 완료 ==="
  log_info "초기 admin 비밀번호: kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
}

main "$@"
