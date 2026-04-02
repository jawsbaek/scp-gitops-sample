# Terraform 백엔드 설정 (공통)
# SCP Object Storage (S3 호환)를 사용하여 Terraform 상태 파일을 원격으로 관리합니다.
# 환경별 bucket/key는 make init 시 -backend-config으로 주입됩니다.
#
# 사용법:
#   make init ENV=dev
#   → -backend-config="bucket=scp-gitops-tfstate-dev"
#   → -backend-config="key=dev/terraform.tfstate"

terraform {
  backend "s3" {
    # SCP Object Storage 엔드포인트 (S3 호환 API)
    endpoints = {
      s3 = "https://object-store.kr-west1.example-cloud.com"
    }

    # 리전 설정 (SCP 리전)
    region = "kr-west1"

    # 상태 파일 암호화 활성화 (필수 보안 설정)
    encrypt       = true
    sse_algorithm = "AES256"

    # S3 Path-style 접근 방식 사용 (SCP Object Storage 호환)
    use_path_style = true

    # SCP는 AWS STS를 사용하지 않으므로 자격 증명 검증 건너뜀
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true

    # 접근 자격 증명은 환경변수로 주입 (Makefile이 자동 매핑)
    # SCP_TF_ACCESS_KEY  → AWS_ACCESS_KEY_ID
    # SCP_TF_SECRET_KEY  → AWS_SECRET_ACCESS_KEY
  }
}
