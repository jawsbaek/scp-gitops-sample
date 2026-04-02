# =============================================================================
# SCP GitOps Infrastructure - 루트 레벨 Terraform 버전 제약
# =============================================================================
# 이 파일은 프로젝트 전체에 적용되는 Terraform 및 Provider 버전을 정의합니다.
# 각 환경별 버전은 environments/{env}/versions.tf 에서 재정의할 수 있습니다.
# =============================================================================

terraform {
  # Terraform CLI 최소 버전 요구사항
  # 1.6 이상: test framework, mock provider 지원
  # 1.7 이상: removed 블록 지원
  # 1.8 이상: provider-defined functions 지원
  required_version = ">= 1.11.0, < 2.0.0"

  required_providers {
    # SCP (Samsung Cloud Platform) Terraform Provider v2
    # https://registry.terraform.io/providers/SamsungSDSCloud/samsungcloudplatformv2
    # 모든 환경(dev/staging/prod)과 동일한 소스 및 버전 사용
    samsungcloudplatformv2 = {
      # OpenTofu 레지스트리 미등록 → Terraform 레지스트리 명시
      source  = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
      version = "3.1.7"
    }

    # Kubernetes Provider - SKE 클러스터 리소스 관리
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 2.27.0, < 3.0.0"
    }

    # Helm Provider - Kubernetes 앱 배포
    helm = {
      source  = "hashicorp/helm"
      version = ">= 2.13.0, < 3.0.0"
    }

    # kubectl Provider - Kubernetes 매니페스트 적용
    # gavinbunney/kubectl는 OpenTofu 레지스트리 미등록(404) → alekc/kubectl로 교체
    kubectl = {
      source  = "alekc/kubectl"
      version = "2.0.2"
    }

    # Random Provider - 리소스 이름 생성
    random = {
      source  = "hashicorp/random"
      version = ">= 3.6.0, < 4.0.0"
    }

    # TLS Provider - 인증서 관리
    tls = {
      source  = "hashicorp/tls"
      version = ">= 4.0.0, < 5.0.0"
    }

    # Local Provider - 로컬 파일 관리
    local = {
      source  = "hashicorp/local"
      version = ">= 2.5.0, < 3.0.0"
    }

    # Null Provider - 프로비저너 실행
    null = {
      source  = "hashicorp/null"
      version = ">= 3.2.0, < 4.0.0"
    }
  }
}
