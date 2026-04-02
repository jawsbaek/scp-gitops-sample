# Bastion 모듈 변수 정의

variable "environment" {
  description = "배포 환경 (dev, staging, prod)"
  type        = string
}

variable "bastion_type" {
  description = "Bastion 용도 구분 (k8s-mgr 또는 db)"
  type        = string
  validation {
    condition     = contains(["k8s-mgr", "db"], var.bastion_type)
    error_message = "bastion_type은 k8s-mgr 또는 db 중 하나여야 합니다."
  }
}

variable "public_subnet_id" {
  description = "Bastion VM을 배치할 퍼블릭 서브넷 ID"
  type        = string
}

variable "admin_cidr" {
  description = "SSH 접근을 허용할 관리자 CIDR 목록"
  type        = list(string)
  default     = []
}

variable "bastion_spec" {
  description = "Bastion VM 사양 (예: s1v2m4)"
  type        = string
  default     = "s1v2m4"
}

variable "bastion_image_id" {
  description = "Bastion VM 이미지 ID (SCP 콘솔 > Compute > 이미지에서 확인 후 dev.tfvars에 설정)"
  type        = string
  default     = ""
}

variable "keypair_name" {
  description = "Bastion VM SSH 키페어 이름"
  type        = string
}

variable "tags" {
  description = "리소스에 적용할 공통 태그"
  type        = map(string)
  default     = {}
}

variable "egress_rules" {
  description = "아웃바운드 트래픽 허용 규칙"
  type = list(object({
    description = optional(string, "")
    protocol    = string
    from_port   = number
    to_port     = number
    cidr        = string
  }))
  default = []
}
