#!/usr/bin/env bash
# OpenBao 초기화 및 정책 적용 스크립트
# 사용법: ./scripts/bootstrap-openbao.sh [ENV]
# 주의: 초기화 키는 안전한 곳에 보관하세요.
set -euo pipefail

# 초기화 키 임시 파일 (보안: 600 권한, 종료 시 자동 삭제)
INIT_FILE=$(mktemp /tmp/openbao-init.XXXXXX.json)
chmod 600 "$INIT_FILE"
trap "rm -f \"$INIT_FILE\"" EXIT

ENV=${1:-dev}
BAO_ADDR="${BAO_ADDR:-https://vault.example.com}"
export BAO_ADDR

echo "=== OpenBao Bootstrap: ENV=${ENV} ==="

# 초기화 여부 확인
if bao status 2>&1 | grep -q "Initialized.*true"; then
  echo "OpenBao already initialized, skipping init"
else
  echo "Initializing OpenBao..."
  bao operator init -key-shares=5 -key-threshold=3 -format=json > "$INIT_FILE"
  echo "Init keys saved to $INIT_FILE (SAVE THIS SECURELY)"
fi

# dev 환경: unseal (shamir)
if [ "$ENV" = "dev" ]; then
  echo "Unsealing OpenBao (dev mode)..."
  if [ ! -s "$INIT_FILE" ]; then
    echo "오류: 초기화 키 파일이 없습니다. 수동으로 unseal하세요."
    exit 1
  fi
  for i in 0 1 2; do
    KEY=$(jq -r ".unseal_keys_b64[$i]" "$INIT_FILE")
    bao operator unseal "$KEY"
  done
fi

# Kubernetes 인증 활성화
echo "Enabling Kubernetes auth..."
bao auth enable kubernetes 2>/dev/null || echo "Kubernetes auth already enabled"

bao write auth/kubernetes/config \
  kubernetes_host="https://kubernetes.default.svc.cluster.local"

# 정책 적용
echo "Applying policies..."
POLICY_DIR="$(dirname "$0")/../cluster-services/openbao"
bao policy write "app-${ENV}" "${POLICY_DIR}/vault-policy-app-${ENV}.hcl"
bao policy write platform "${POLICY_DIR}/vault-policy-platform.hcl"
bao policy write external-secrets "${POLICY_DIR}/vault-policy-external-secrets.hcl"

# K8s 역할 설정 (각 앱 서비스어카운트)
for APP in itop umami langraph-agent; do
  bao write "auth/kubernetes/role/${APP}" \
    bound_service_account_names="${APP}" \
    bound_service_account_namespaces="${APP}" \
    policies="app-${ENV}" \
    ttl=1h
  echo "Role created: ${APP}"
done

# KV v2 시크릿 엔진 활성화
bao secrets enable -path=secret kv-v2 2>/dev/null || echo "KV v2 already enabled"

echo "=== OpenBao Bootstrap 완료 ==="
echo "다음 단계: ./scripts/seed-secrets.sh 실행하여 초기 시크릿 입력"
