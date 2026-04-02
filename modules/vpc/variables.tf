# VPC 모듈 변수 정의
# Samsung Cloud Platform (SCP) VPC 리소스 생성에 필요한 모든 변수를 선언합니다.

variable "vpc_name" {
  description = "VPC 이름"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR 블록 (예: 10.0.0.0/16)"
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "유효한 IPv4 CIDR 형식이어야 합니다 (예: 10.0.0.0/16)."
  }
}

variable "environment" {
  description = "배포 환경 (dev, staging, prod)"
  type        = string
}

# 퍼블릭 서브넷 설정
variable "public_subnets" {
  description = "퍼블릭 서브넷 설정 목록"
  type = list(object({
    name              = string
    cidr              = string
    availability_zone = string
  }))
  default = []
}

# 프라이빗 서브넷 설정
variable "private_subnets" {
  description = "프라이빗 서브넷 설정 목록"
  type = list(object({
    name              = string
    cidr              = string
    availability_zone = string
  }))
  default = []
}

variable "enable_nat_gateway" {
  description = "NAT Gateway 활성화 여부 (프라이빗 서브넷의 외부 통신을 위해 필요)"
  type        = bool
  default     = true
}

variable "enable_proxy_nat_gateway" {
  description = "프록시 서브넷 전용 NAT Gateway 활성화 여부 (Squid VM 전용 고정 출구 IP 확보)"
  type        = bool
  default     = false
}

variable "enable_internet_gateway" {
  description = "Internet Gateway 활성화 여부 (퍼블릭 서브넷의 인터넷 접근을 위해 필요)"
  type        = bool
  default     = true
}

variable "internet_gateway_type" {
  description = "Internet Gateway 타입 (IGW, GGW, SIGW)"
  type        = string
  default     = "IGW"
}

variable "public_ip_type" {
  description = "NAT Gateway용 Public IP 타입 (예: PUBLIC)"
  type        = string
  default     = "PUBLIC"
}

variable "tags" {
  description = "모든 리소스에 적용할 공통 태그"
  type        = map(string)
  default     = {}
}
