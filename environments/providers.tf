# SCP Provider v2 설정 (공통)
# Samsung Cloud Platform Terraform Provider v2를 사용합니다.
# 자격 증명은 환경변수(SCP_TF_ACCESS_KEY, SCP_TF_SECRET_KEY)로 주입합니다.

terraform {
  required_version = ">= 1.11.0"

  required_providers {
    samsungcloudplatformv2 = {
      source  = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
      version = "3.1.7"
    }
    null = {
      source  = "hashicorp/null"
      version = ">= 3.0"
    }
  }
}

provider "samsungcloudplatformv2" {
  auth_url       = "https://iam.example-cloud.com/v1"
  default_region = var.region
  # account_id = var.account_id  # HMAC 서명 실패 유발 — SCP IAM 토큰 기반 인증에서 불필요
}
