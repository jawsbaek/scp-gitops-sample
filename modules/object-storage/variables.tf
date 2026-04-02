# Object Storage 모듈 변수 정의
# SCP Object Storage 버킷 리소스 생성에 필요한 모든 변수를 선언합니다.

variable "bucket_name" {
  description = "Object Storage 버킷 이름 (전역 고유)"
  type        = string
}

variable "region" {
  description = "버킷을 생성할 SCP 리전 (예: kr-west1)"
  type        = string
  default     = "kr-west1"
  validation {
    condition     = contains(["kr-west1", "kr-east1"], var.region)
    error_message = "region은 SCP v2 제공 리전(kr-west1, kr-east1)만 허용됩니다 (데이터 주권 정책)."
  }
}

variable "account_id" {
  description = "SCP 프로젝트 ID"
  type        = string
}

variable "environment" {
  description = "배포 환경 (dev, staging, prod)"
  type        = string
}

# =============================================
# 버저닝 설정
# =============================================

variable "enable_versioning" {
  description = "버저닝 활성화 여부 (이전 버전 객체 보존)"
  type        = bool
  default     = true
}

# =============================================
# 암호화 설정
# =============================================

variable "enable_encryption" {
  description = "서버 사이드 암호화 활성화 여부 (AES256)"
  type        = bool
  default     = true
}

# =============================================
# 라이프사이클 정책
# =============================================

variable "lifecycle_rules" {
  description = "라이프사이클 규칙 목록. 특정 prefix의 객체를 지정 일수 후 자동 삭제합니다."
  type = list(object({
    prefix          = string
    expiration_days = number
  }))
  default = []
}

variable "tags" {
  description = "모든 리소스에 적용할 공통 태그"
  type        = map(string)
  default     = {}
}
