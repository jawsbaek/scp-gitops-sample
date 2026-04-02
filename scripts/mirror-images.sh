#!/usr/bin/env bash
# =============================================================================
# SCP Container Registry 이미지 미러링 스크립트
# 퍼블릭 소스 이미지를 SCR public endpoint로 pull → retag → push
#
# 사용법:
#   ./scripts/mirror-images.sh              # 전체 미러링
#   ./scripts/mirror-images.sh --dry-run    # 실제 push 없이 목록만 출력
#   ./scripts/mirror-images.sh --login-only # 로그인 테스트만
#
# 사전 조건:
#   - docker 또는 nerdctl 설치
#   - SCR 자격증명: SCP_SCR_USERNAME, SCP_SCR_PASSWORD 환경변수
# =============================================================================

set -euo pipefail

# =============================================================================
# 설정
# =============================================================================
SCR_PUBLIC="service.example-cloud.com"
SCR_PRIVATE="service.example-cloud.com"

# docker 또는 nerdctl 자동 감지
DOCKER="${DOCKER_CMD:-$(command -v nerdctl 2>/dev/null || command -v docker 2>/dev/null)}"
DRY_RUN=false

# 색상
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'

# =============================================================================
# 이미지 매핑: SOURCE → SCR_PATH
# 형식: "PUBLIC_SOURCE_IMAGE SCR_DESTINATION_PATH"
# =============================================================================
declare -a IMAGES=(
  # GitOps
  "quay.io/argoproj/argocd:v2.13.3                              argoproj/argocd:v2.13.3"
  "docker.io/redis:7.2.4-alpine                                  redis/redis:7.2.4-alpine"
  "quay.io/argoproj/argo-rollouts:v1.7.2                        argoproj/argo-rollouts:v1.7.2"
  "quay.io/argoproj/kubectl-argo-rollouts:v1.7.2                argoproj/kubectl-argo-rollouts:v1.7.2"

  # 시크릿 관리
  "docker.io/openbao/openbao:2.2.0                              openbao/openbao:2.2.0"
  "docker.io/openbao/openbao-k8s:2.2.0                         openbao/openbao-k8s:2.2.0"
  "docker.io/hashicorp/vault:1.15.2                             hashicorp/vault:1.15.2"
  "docker.io/hashicorp/vault-k8s:1.4.1                         hashicorp/vault-k8s:1.4.1"
  "ghcr.io/external-secrets/external-secrets:v0.10.7            external-secrets/external-secrets:v0.10.7"

  # 데이터베이스 / 스토리지
  "ghcr.io/cloudnative-pg/cloudnative-pg:1.28.1                cnpg/cloudnative-pg:1.28.1"
  "docker.io/clickhouse/clickhouse-server:25.5.6                clickhouse/clickhouse-server:25.5.6"
  "docker.io/mariadb:11.8                                       mariadb/mariadb:11.8"

  # 모니터링 (SigNoz + OTel)
  "docker.io/signoz/signoz:v0.110.1                             signoz/signoz:v0.110.1"
  "docker.io/signoz/signoz-otel-collector:v0.129.13             signoz/signoz-otel-collector:v0.129.13"
  "docker.io/signoz/signoz-otelcol:v0.129.13                   signoz/signoz-otelcol:v0.129.13"
  "docker.io/otel/opentelemetry-collector-contrib:0.115.0       otel/opentelemetry-collector-contrib:0.115.0"

  # 서비스 메쉬 (Istio)
  "docker.io/istio/pilot:1.29.0                                 istio/pilot:1.29.0"
  "docker.io/istio/proxyv2:1.29.0                              istio/proxyv2:1.29.0"

  # 베이스 유틸리티
  "docker.io/busybox:1.36.1                                     base/busybox:1.36.1"
  "docker.io/curlimages/curl:8.5.0                              base/curl:8.5.0"

  # 앱 워크로드 (공개 소스가 있는 경우)
  "ghcr.io/umami-software/umami:postgresql-v2.13.2              umami/umami:2.13.2"
  "docker.io/combodo/itop:3.2.0                                 itop/itop:3.2.0"
)

# 커스텀 빌드 필요 이미지 (자동 미러 불가)
declare -a CUSTOM_IMAGES=(
  "langraph/agent:1.0.0-dev.1   # 직접 빌드 필요: app-manifests/langraph-agent/"
  "sample/app:1.0.0             # 직접 빌드 필요: 소스 미확인"
)

# =============================================================================
# 헬퍼 함수
# =============================================================================
log_info()    { echo -e "${BLUE}[INFO]${NC} $*"; }
log_success() { echo -e "${GREEN}[OK]${NC}   $*"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC} $*"; }
log_error()   { echo -e "${RED}[FAIL]${NC} $*"; }

mirror_image() {
  local src="${1// /}"   # trim whitespace
  local dst_path="${2// /}"
  local dst="${SCR_PUBLIC}/${dst_path}"

  if [[ "$DRY_RUN" == "true" ]]; then
    echo "  [DRY-RUN] $src → $dst"
    return 0
  fi

  log_info "PULL  $src"
  if ! "$DOCKER" pull "$src" 2>&1 | tail -1; then
    log_error "pull 실패: $src"
    return 1
  fi

  log_info "TAG   $dst"
  "$DOCKER" tag "$src" "$dst"

  log_info "PUSH  $dst"
  if "$DOCKER" push "$dst" 2>&1 | tail -2; then
    log_success "$dst_path"
    # 로컬 이미지 정리 (디스크 절약)
    "$DOCKER" rmi "$src" "$dst" 2>/dev/null || true
  else
    log_error "push 실패: $dst"
    return 1
  fi
}

# =============================================================================
# 메인
# =============================================================================
LOGIN_ONLY=false
for arg in "$@"; do
  case "$arg" in
    --dry-run)    DRY_RUN=true ;;
    --login-only) LOGIN_ONLY=true ;;
  esac
done

echo ""
echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE} SCP Container Registry 이미지 미러링${NC}"
echo -e "${BLUE} 대상: ${SCR_PUBLIC}${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""

# 로그인 (dry-run 시 스킵)
if [[ "$DRY_RUN" != "true" ]]; then
  log_info "SCR 로그인 중..."
  if [[ -z "${SCP_SCR_USERNAME:-}" || -z "${SCP_SCR_PASSWORD:-}" ]]; then
    log_warn "SCP_SCR_USERNAME / SCP_SCR_PASSWORD 환경변수가 없습니다."
    log_warn "인터랙티브 로그인을 시도합니다..."
    "$DOCKER" login "$SCR_PUBLIC"
  else
    echo "${SCP_SCR_PASSWORD}" | "$DOCKER" login "$SCR_PUBLIC" \
      --username "$SCP_SCR_USERNAME" --password-stdin
  fi
  log_success "SCR 로그인 완료"
  echo ""
  [[ "$LOGIN_ONLY" == "true" ]] && exit 0
fi

# 커스텀 이미지 안내
echo -e "${YELLOW}[주의] 아래 이미지는 직접 빌드 후 push 필요:${NC}"
for img in "${CUSTOM_IMAGES[@]}"; do
  echo "  - ${SCR_PUBLIC}/${img}"
done
echo ""

# 미러링 실행
TOTAL=${#IMAGES[@]}
SUCCESS=0
FAILED=0
FAILED_LIST=()

echo -e "${BLUE}총 ${TOTAL}개 이미지 미러링 시작...${NC}"
echo ""

for entry in "${IMAGES[@]}"; do
  # 공백 기준으로 src / dst 분리 (다중공백 허용)
  src=$(echo "$entry" | awk '{print $1}')
  dst=$(echo "$entry" | awk '{print $2}')

  if mirror_image "$src" "$dst"; then
    ((SUCCESS++)) || true
  else
    ((FAILED++)) || true
    FAILED_LIST+=("$src")
  fi
  echo ""
done

# =============================================================================
# 결과 요약
# =============================================================================
echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE} 결과 요약${NC}"
echo -e "${BLUE}================================================${NC}"
echo -e "  전체: ${TOTAL}개"
echo -e "  ${GREEN}성공: ${SUCCESS}개${NC}"
echo -e "  ${RED}실패: ${FAILED}개${NC}"

if [[ ${#FAILED_LIST[@]} -gt 0 ]]; then
  echo ""
  echo -e "${RED}실패 이미지:${NC}"
  for img in "${FAILED_LIST[@]}"; do
    echo "  - $img"
  done
  exit 1
fi

echo ""
echo -e "${GREEN}✅ 미러링 완료!${NC}"
echo ""
echo "이제 클러스터에서 아래 레지스트리로 이미지를 pull할 수 있습니다:"
echo "  ${SCR_PRIVATE}/<image>:<tag>"
