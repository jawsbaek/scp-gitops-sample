#!/usr/bin/env bash
# SKE kubeconfig 다운로드 및 설정

setup_kubeconfig() {
  local env="${1:-dev}"
  local kubeconfig_path="${HOME}/.kube/scp-${env}"
  local env_dir
  env_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/environments"

  echo "[INFO] kubeconfig 설정 중 (ENV=${env})"

  # kubeconfig 설정
  # modules/ske-cluster/outputs.tf에 kubeconfig output이 없으므로
  # SCP 콘솔 또는 CLI에서 kubeconfig를 수동으로 다운로드해야 합니다.
  #
  # SCP SKE kubeconfig 취득 방법:
  #   1) SCP 콘솔 → Kubernetes Engine → 클러스터 선택 → kubeconfig 다운로드
  #   2) SCP CLI: scp ske get-kubeconfig --cluster-name <name> --region kr-west1
  #
  # TODO: modules/ske-cluster/outputs.tf에 kubeconfig output 추가 후 자동화 가능:
  #   output "cluster_kubeconfig" {
  #     value     = samsungcloudplatformv2_ske_cluster.main.kubeconfig
  #     sensitive = true
  #   }
  if [ -f "${kubeconfig_path}" ]; then
    export KUBECONFIG="${kubeconfig_path}"
    echo "[INFO] 기존 kubeconfig 사용: ${kubeconfig_path}"
  elif [ -n "${KUBECONFIG:-}" ]; then
    echo "[INFO] 환경변수 KUBECONFIG 사용: ${KUBECONFIG}"
  else
    echo "[WARN] kubeconfig 없음. 아래 중 하나를 실행하세요:"
    echo "       1) SCP 콘솔에서 kubeconfig 다운로드 후 ${kubeconfig_path}에 저장"
    echo "       2) export KUBECONFIG=<kubeconfig 경로>"
  fi

  # 클러스터 연결 확인
  if kubectl cluster-info &>/dev/null; then
    echo "[INFO] 클러스터 연결 확인 완료"
  else
    echo "[ERROR] 클러스터 연결 실패. KUBECONFIG를 확인하세요." >&2
    return 1
  fi
}
