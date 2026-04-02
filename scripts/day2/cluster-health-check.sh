#!/usr/bin/env bash
# 클러스터 전체 헬스체크 스크립트
# 사용법: make health-check ENV=dev
set -euo pipefail

PASS=0
FAIL=0

check() {
  local name="$1"
  local cmd="$2"
  if eval "${cmd}" &>/dev/null; then
    echo "  [PASS] ${name}"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] ${name}"
    FAIL=$((FAIL + 1))
  fi
}

echo "=== 클러스터 헬스체크 ==="

echo ""
echo "[노드]"
check "노드 Ready 상태" "kubectl get nodes | grep -v NotReady | grep -q Ready"

echo ""
echo "[시스템 컴포넌트]"
check "ArgoCD 실행 중" "kubectl get pods -n argocd | grep -q Running"
check "Vault 실행 중" "kubectl get pods -n vault | grep -q Running"
check "ESO 실행 중" "kubectl get pods -n external-secrets | grep -q Running"
check "Istio 실행 중" "kubectl get pods -n istio-system | grep -q Running"
check "모니터링 실행 중" "kubectl get pods -n monitoring | grep -q Running"
check "cert-manager 실행 중" "kubectl get pods -n cert-manager | grep -q Running"

echo ""
echo "[스토리지]"
check "StorageClass 존재" "kubectl get sc | grep -q bs-sc"
check "Vault Unsealed" "kubectl exec -n vault openbao-0 -- vault status 2>/dev/null | grep -q 'Sealed.*false'"

echo ""
echo "[정책]"
check "Kyverno 정책 활성화" "kubectl get clusterpolicy | grep -q Ready"
check "ClusterSecretStore 유효" "kubectl get clustersecretstore vault-backend -o jsonpath='{.status.conditions[0].type}' 2>/dev/null | grep -q Valid"

echo ""
echo "=== 결과: PASS ${PASS} / FAIL ${FAIL} ==="
[ "${FAIL}" -eq 0 ] && exit 0 || exit 1
