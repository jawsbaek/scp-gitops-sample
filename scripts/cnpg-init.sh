#!/usr/bin/env bash
# CNPG 클러스터 상태 확인 스크립트
set -euo pipefail

echo "=== CloudNativePG 상태 확인 ==="
echo ""
echo "--- CNPG Operator 파드 ---"
kubectl get pods -n cnpg-system

echo ""
echo "--- CNPG 클러스터 목록 ---"
kubectl get cluster -A

echo ""
echo "--- 개별 클러스터 상태 ---"
for NS in itop umami langraph-agent; do
  echo ""
  echo "## ${NS} DB 클러스터:"
  kubectl get cluster -n "${NS}" 2>/dev/null || echo "  (없음)"
  kubectl get pods -n "${NS}" -l cnpg.io/cluster 2>/dev/null || true
done

echo ""
echo "--- PVC 상태 ---"
kubectl get pvc -A -l cnpg.io/cluster
