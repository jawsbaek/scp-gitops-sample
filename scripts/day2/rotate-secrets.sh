#!/usr/bin/env bash
# Secret 수동 rotation 스크립트
# 사용법: make rotate-secrets ENV=dev
set -euo pipefail

ENV="${ENV:-dev}"

echo "[INFO] Secret rotation 시작 (ENV=${ENV})"

# ESO ExternalSecret 강제 갱신
echo "[INFO] ExternalSecret 강제 갱신"
for ns in dev-apps staging-apps prod-apps argocd; do
  kubectl annotate externalsecret --all -n "${ns}" \
    force-sync="$(date +%s)" --overwrite 2>/dev/null || true
done

# ArgoCD repo secret 상태 확인
echo "[INFO] ArgoCD 저장소 연결 상태 확인"
kubectl -n argocd get secret argocd-repo-gitlab \
  -o jsonpath='{.metadata.name}' 2>/dev/null && \
  echo " [OK]" || echo " [WARN] argocd-repo-gitlab Secret 없음"

echo "[INFO] Secret rotation 완료"
