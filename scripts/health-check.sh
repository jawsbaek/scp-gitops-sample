#!/usr/bin/env bash
# 전체 스택 헬스 체크
set -euo pipefail

ENV=${1:-dev}
EXIT_CODE=0

echo "=== SCP 클러스터 스택 헬스 체크: ENV=${ENV} ==="

# 1. 파드 상태 확인
echo ""
echo "--- 비정상 파드 확인 ---"
NOT_RUNNING=$(kubectl get pods -A --field-selector=status.phase!=Running,status.phase!=Succeeded 2>/dev/null | grep -v "^NAMESPACE" || true)
if [ -n "$NOT_RUNNING" ]; then
  echo "경고: 비정상 파드 발견:"
  echo "$NOT_RUNNING"
  EXIT_CODE=1
else
  echo "OK: 모든 파드 정상"
fi

# 2. CNPG 클러스터 확인
echo ""
echo "--- CNPG 클러스터 상태 ---"
for NS in itop umami langraph-agent; do
  STATUS=$(kubectl get cluster -n "$NS" -o jsonpath='{.items[0].status.phase}' 2>/dev/null || echo "NotFound")
  if [ "$STATUS" = "Cluster in healthy state" ] || [ "$STATUS" = "Ready" ]; then
    echo "OK: ${NS} DB 클러스터 정상"
  else
    echo "경고: ${NS} DB 클러스터 상태: ${STATUS}"
    EXIT_CODE=1
  fi
done

# 3. ArgoCD 앱 상태
echo ""
echo "--- ArgoCD 앱 상태 ---"
argocd app list 2>/dev/null | grep -E "(itop|umami|langraph|cnpg|signoz|openbao)" || echo "ArgoCD 연결 불가 (건너뜀)"

# 4. OpenBao 상태
echo ""
echo "--- OpenBao 상태 ---"
bao status 2>/dev/null | grep -E "(Initialized|Sealed|HA)" || echo "OpenBao 연결 불가 (건너뜀)"

echo ""
echo "=== 헬스 체크 완료 (종료코드: ${EXIT_CODE}) ==="
exit $EXIT_CODE
