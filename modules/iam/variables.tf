# IAM 모듈 변수 정의
# SCP IAM 역할, 정책, 그룹 리소스 생성에 필요한 모든 변수를 선언합니다.

variable "environment" {
  description = "배포 환경 (dev, staging, prod)"
  type        = string
}

# =============================================
# IAM 역할 설정
# =============================================

variable "role_name" {
  description = "IAM 역할 이름"
  type        = string
}

variable "role_description" {
  description = "IAM 역할 설명"
  type        = string
  default     = ""
}

variable "trust_policy" {
  description = "IAM 역할 신뢰 정책 (JSON 형식). 이 역할을 수임할 수 있는 주체를 정의합니다."
  type        = string
}

# =============================================
# IAM 정책 설정
# =============================================

variable "policy_name" {
  description = "IAM 정책 이름"
  type        = string
}

variable "policy_document" {
  description = "IAM 정책 문서 (JSON 형식). 허용/거부할 액션 및 리소스를 정의합니다."
  type        = string
}

# =============================================
# IAM 그룹 설정
# =============================================

variable "group_name" {
  description = "IAM 그룹 이름"
  type        = string
}

variable "group_members" {
  description = "IAM 그룹에 추가할 사용자 ID 목록 (비어있으면 멤버십 리소스를 생성하지 않음)"
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "모든 리소스에 적용할 공통 태그"
  type        = map(string)
  default     = {}
}
