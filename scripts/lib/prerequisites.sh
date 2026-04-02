#!/usr/bin/env bash
# 필수 CLI 도구 버전 검증

check_prerequisites() {
  local errors=0

  # kubectl 확인
  if ! command -v kubectl &>/dev/null; then
    echo "[ERROR] kubectl 미설치" >&2; errors=$((errors+1))
  else
    echo "[INFO] kubectl: $(kubectl version --client --short 2>/dev/null | head -1)"
  fi

  # helm 확인
  if ! command -v helm &>/dev/null; then
    echo "[ERROR] helm 미설치" >&2; errors=$((errors+1))
  else
    echo "[INFO] helm: $(helm version --short 2>/dev/null)"
  fi

  # tofu 확인
  if ! command -v tofu &>/dev/null; then
    echo "[ERROR] tofu 미설치" >&2; errors=$((errors+1))
  else
    echo "[INFO] tofu: $(tofu version | head -1)"
  fi

  # argocd CLI 확인 (선택적)
  if command -v argocd &>/dev/null; then
    echo "[INFO] argocd: $(argocd version --client --short 2>/dev/null | head -1)"
  else
    echo "[WARN] argocd CLI 미설치 (선택 사항)"
  fi

  if [ "${errors}" -gt 0 ]; then
    echo "[ERROR] 필수 도구 ${errors}개 누락. 설치 후 재실행하세요." >&2
    return 1
  fi
}
