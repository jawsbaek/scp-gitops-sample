#!/usr/bin/env bash
# Helm 차트 초기 미러링 Bootstrap 스크립트
#
# SCP Container Registry(OCI)에 7개 차트를 업로드하고
# Argo CD OCI Helm 레지스트리를 등록합니다.
#
# 사용법:
#   export OCI_HELM_PUBLIC_ENDPOINT=service.example-cloud.com
#   export OCI_HELM_PRIVATE_ENDPOINT=service.example-cloud.com
#   export SCR_ACCESS_KEY_ID=<SCP IAM Access Key ID>
#   export SCR_SECRET_ACCESS_KEY=<SCP IAM Secret Access Key>
#   export SQUID_PROXY=http://<squid-vm-ip>:43128
#   ./scripts/bootstrap-helm-charts.sh
#
# 선택 옵션:
#   PUSH_ONLY=true    — 차트 업로드만 (Argo CD 등록 건너뜀)
#   REGISTER_ONLY=true — Argo CD 등록만 (차트 업로드 건너뜀)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
WORK_DIR="/tmp/helm-charts-bootstrap"
ARGOCD_NS="argocd"

# ─── 필수 환경변수 확인 ────────────────────────────────────────────────────────
: "${OCI_HELM_PUBLIC_ENDPOINT:?OCI_HELM_PUBLIC_ENDPOINT 환경변수 필요 (SCP CR 공개 엔드포인트)}"
: "${OCI_HELM_PRIVATE_ENDPOINT:?OCI_HELM_PRIVATE_ENDPOINT 환경변수 필요 (SCP CR 내부 엔드포인트)}"
: "${SCR_ACCESS_KEY_ID:?SCR_ACCESS_KEY_ID 환경변수 필요 (SCP IAM Access Key ID)}"
: "${SCR_SECRET_ACCESS_KEY:?SCR_SECRET_ACCESS_KEY 환경변수 필요 (SCP IAM Secret Access Key)}"
: "${SQUID_PROXY:?SQUID_PROXY 환경변수 필요 (예: http://10.0.10.5:43128)}"

PUSH_ONLY="${PUSH_ONLY:-false}"
REGISTER_ONLY="${REGISTER_ONLY:-false}"

log_info()  { echo "[INFO]  $*"; }
log_ok()    { echo "[OK]    $*"; }
log_warn()  { echo "[WARN]  $*"; }
log_error() { echo "[ERROR] $*" >&2; }

# ─── 사전 조건 확인 ────────────────────────────────────────────────────────────
check_prerequisites() {
  log_info "사전 조건 확인 중..."
  local missing=()
  command -v helm    &>/dev/null || missing+=("helm")
  command -v kubectl &>/dev/null || missing+=("kubectl")
  if [[ ${#missing[@]} -gt 0 ]]; then
    log_error "다음 도구가 필요합니다: ${missing[*]}"
    exit 1
  fi

  # helm-push 플러그인 확인 (ChartMuseum push; OCI는 helm push 내장)
  # OCI는 별도 플러그인 불필요 (helm 3.8+)
  local helm_ver
  helm_ver=$(helm version --short 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
  local helm_major helm_minor
  helm_major=$(echo "${helm_ver}" | cut -d. -f1)
  helm_minor=$(echo "${helm_ver}" | cut -d. -f2)
  if [[ "${helm_major}" -lt 3 ]] || { [[ "${helm_major}" -eq 3 ]] && [[ "${helm_minor}" -lt 8 ]]; }; then
    log_error "Helm 3.8 이상 필요 (현재: ${helm_ver}). OCI push 지원 버전으로 업그레이드하세요."
    exit 1
  fi
  log_ok "Helm ${helm_ver} 확인"
}

# ─── Helm 차트 목록 ────────────────────────────────────────────────────────────
# 형식: "차트명|업스트림 저장소 URL|버전"
CHARTS=(
  "openbao|https://openbao.github.io/openbao-helm|0.9.0"
  "signoz|https://charts.signoz.io|0.110.1"
  "k8s-infra|https://charts.signoz.io|0.13.2"
  "opentelemetry-collector|https://open-telemetry.github.io/opentelemetry-helm-charts|0.108.0"
  "base|https://istio-release.storage.googleapis.com/charts|1.29.0"
  "istiod|https://istio-release.storage.googleapis.com/charts|1.29.0"
  "gateway|https://istio-release.storage.googleapis.com/charts|1.29.0"
)

# ─── SCP CR OCI 로그인 ─────────────────────────────────────────────────────────
login_scr() {
  log_info "SCP Container Registry 로그인: ${OCI_HELM_PUBLIC_ENDPOINT}"
  echo "${SCR_SECRET_ACCESS_KEY}" | helm registry login "${OCI_HELM_PUBLIC_ENDPOINT}" \
    --username "${SCR_ACCESS_KEY_ID}" \
    --password-stdin
  log_ok "로그인 성공"
}

# ─── 차트 다운로드 및 업로드 ───────────────────────────────────────────────────
push_charts() {
  mkdir -p "${WORK_DIR}"
  log_info "Helm 차트 다운로드 → SCP CR OCI 업로드"
  log_info "  공개 엔드포인트: ${OCI_HELM_PUBLIC_ENDPOINT}"
  log_info "  Squid 프록시:   ${SQUID_PROXY}"

  local OCI_TARGET="oci://${OCI_HELM_PUBLIC_ENDPOINT}/platform/helm"

  for entry in "${CHARTS[@]}"; do
    local name repo version
    name=$(echo "${entry}" | cut -d'|' -f1)
    repo=$(echo "${entry}" | cut -d'|' -f2)
    version=$(echo "${entry}" | cut -d'|' -f3)
    local tgz="${WORK_DIR}/${name}-${version}.tgz"

    # 이미 업로드된 경우 건너뜀
    if helm show chart "${OCI_TARGET}/${name}" --version "${version}" &>/dev/null 2>&1; then
      log_ok "${name}:${version} 이미 존재 — 건너뜀"
      continue
    fi

    log_info "⬇  ${name} v${version} 다운로드 중 (${repo})"
    https_proxy="${SQUID_PROXY}" http_proxy="${SQUID_PROXY}" \
      helm pull "${name}" \
        --repo "${repo}" \
        --version "${version}" \
        --destination "${WORK_DIR}" \
        --untar=false

    log_info "⬆  ${name} v${version} SCP CR OCI 업로드 중"
    helm push "${tgz}" "${OCI_TARGET}"
    log_ok "${name}:${version} 업로드 완료"
    rm -f "${tgz}"
  done

  log_ok "모든 차트 업로드 완료"
  log_info "업로드된 차트 목록:"
  for entry in "${CHARTS[@]}"; do
    local name version
    name=$(echo "${entry}" | cut -d'|' -f1)
    version=$(echo "${entry}" | cut -d'|' -f3)
    echo "  - ${OCI_TARGET}/${name}:${version}"
  done
}

# ─── Argo CD OCI 레지스트리 등록 ──────────────────────────────────────────────
register_argocd_repo() {
  log_info "Argo CD OCI Helm 레지스트리 등록 중..."

  # OCI Secret을 실제 값으로 생성 (플레이스홀더 교체)
  kubectl -n "${ARGOCD_NS}" create secret generic scp-oci-helm-registry \
    --from-literal=type=helm \
    --from-literal=name=scp-oci-helm-registry \
    --from-literal=url="oci://${OCI_HELM_PRIVATE_ENDPOINT}/platform/helm" \
    --from-literal=enableOCI=true \
    --from-literal=username="${SCR_ACCESS_KEY_ID}" \
    --from-literal=password="${SCR_SECRET_ACCESS_KEY}" \
    --dry-run=client -o yaml | \
    kubectl label --local -f - \
      argocd.argoproj.io/secret-type=repository \
      managed-by=scp-gitops \
      -o yaml | \
    kubectl apply -f -

  log_ok "Argo CD OCI 레지스트리 등록 완료"

  # Argo CD Application의 OCI 플레이스홀더를 실제 private endpoint로 패치
  log_info "Argo CD Application repoURL 패치 중 (OCI_HELM_REGISTRY → ${OCI_HELM_PRIVATE_ENDPOINT})"

  # 파일 기반 플레이스홀더 교체 (GitOps 저장소 내 파일은 플레이스홀더 유지,
  # Argo CD 내부 Application 오브젝트만 패치)
  for app in openbao-dev openbao-staging openbao-prod; do
    if kubectl -n "${ARGOCD_NS}" get application "${app}" &>/dev/null; then
      kubectl -n "${ARGOCD_NS}" patch application "${app}" \
        --type=json \
        -p="[{\"op\":\"replace\",\"path\":\"/spec/source/repoURL\",\"value\":\"oci://${OCI_HELM_PRIVATE_ENDPOINT}/platform/helm\"}]"
      log_ok "  ${app} repoURL 패치 완료"
    else
      log_warn "  ${app} Application 없음 — 나중에 apply 후 자동 반영"
    fi
  done

  log_info "Kustomize helmCharts 기반 서비스(monitoring, service-mesh)는"
  log_info "Argo CD 레지스트리 Secret을 통해 자동 인증됩니다."
}

# ─── 검증 ──────────────────────────────────────────────────────────────────────
verify() {
  log_info "업로드 검증 중..."
  local OCI_TARGET="oci://${OCI_HELM_PUBLIC_ENDPOINT}/platform/helm"
  local failed=0

  for entry in "${CHARTS[@]}"; do
    local name version
    name=$(echo "${entry}" | cut -d'|' -f1)
    version=$(echo "${entry}" | cut -d'|' -f3)
    if helm show chart "${OCI_TARGET}/${name}" --version "${version}" &>/dev/null 2>&1; then
      log_ok "  ${name}:${version} ✓"
    else
      log_error "  ${name}:${version} ✗ — 확인 필요"
      ((failed++)) || true
    fi
  done

  if [[ ${failed} -gt 0 ]]; then
    log_error "${failed}개 차트 검증 실패"
    exit 1
  fi
  log_ok "모든 차트 검증 통과"
}

# ─── 메인 ──────────────────────────────────────────────────────────────────────
main() {
  log_info "============================================================"
  log_info "  SCP CR OCI Helm 차트 Bootstrap"
  log_info "  공개 엔드포인트: ${OCI_HELM_PUBLIC_ENDPOINT}"
  log_info "  내부 엔드포인트: ${OCI_HELM_PRIVATE_ENDPOINT}"
  log_info "  차트 수: ${#CHARTS[@]}"
  log_info "============================================================"

  check_prerequisites

  if [[ "${REGISTER_ONLY}" != "true" ]]; then
    login_scr
    push_charts
    verify
  fi

  if [[ "${PUSH_ONLY}" != "true" ]]; then
    register_argocd_repo
  fi

  log_info "============================================================"
  log_ok "Bootstrap 완료!"
  log_info "다음 단계:"
  log_info "  1. Argo CD 동기화: argocd app sync openbao-dev"
  log_info "  2. monitoring 앱 동기화 후 SigNoz 접속 확인"
  log_info "  3. service-mesh Istio 설치 확인: kubectl -n istio-system get pods"
  log_info "============================================================"

  rm -rf "${WORK_DIR}"
}

main "$@"
