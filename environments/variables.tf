# 환경 공통 변수 선언
# 모든 환경(dev/staging/prod)에서 공유하는 변수를 선언합니다.
# 환경별 값은 {env}.tfvars 파일에서 설정합니다.

# =============================================
# 공통 설정
# =============================================

variable "region" {
  description = "SCP 리전 (예: kr-west1)"
  type        = string
  default     = "kr-west1"
  validation {
    condition     = contains(["kr-west1", "kr-east1"], var.region)
    error_message = "region은 SCP v2 제공 리전(kr-west1, kr-east1)만 허용됩니다."
  }
}

variable "account_id" {
  description = "SCP 프로젝트 ID"
  type        = string
}

variable "environment" {
  description = "배포 환경 이름 (dev, staging, prod)"
  type        = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment는 dev, staging, prod 중 하나여야 합니다."
  }
}

variable "common_tags" {
  description = "모든 리소스에 공통으로 적용할 태그"
  type        = map(string)
  default     = {}
}

variable "extra_tags" {
  description = "환경별 추가 태그 (예: prod의 Criticality=high)"
  type        = map(string)
  default     = {}
}

# =============================================
# VPC 설정
# =============================================

variable "vpc_name" {
  description = "VPC 이름"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR 블록"
  type        = string
}

variable "public_subnets" {
  description = "퍼블릭 서브넷 설정"
  type = list(object({
    name              = string
    cidr              = string
    availability_zone = string
  }))
}

variable "private_subnets" {
  description = "프라이빗 서브넷 설정"
  type = list(object({
    name              = string
    cidr              = string
    availability_zone = string
  }))
}

# =============================================
# 서브넷 역할 매핑 (이름 기반)
# =============================================

variable "k8s_subnet_name" {
  description = "K8s 클러스터용 프라이빗 서브넷 이름"
  type        = string
}

variable "db_subnet_name" {
  description = "데이터베이스용 프라이빗 서브넷 이름"
  type        = string
}

variable "proxy_subnet_name" {
  description = "Squid 프록시 LB용 프라이빗 서브넷 이름 (빈 문자열이면 비활성화)"
  type        = string
  default     = ""
}

variable "k8s_node_subnet_names" {
  description = "K8s 노드가 배치될 서브넷 이름 목록 (멀티 AZ)"
  type        = list(string)
  default     = []
}

# =============================================
# 네트워크 CIDR (보안 그룹 규칙용)
# =============================================

variable "k8s_cidr" {
  description = "K8s 서브넷 CIDR 또는 수퍼넷 (보안 그룹 규칙용)"
  type        = string
}

variable "db_cidr" {
  description = "DB 서브넷 CIDR 또는 수퍼넷 (보안 그룹 규칙용)"
  type        = string
}

variable "public_cidr" {
  description = "퍼블릭 서브넷 CIDR 또는 수퍼넷 (보안 그룹 규칙용)"
  type        = string
}

variable "proxy_cidr" {
  description = "프록시 서브넷 CIDR (보안 그룹 규칙용)"
  type        = string
}

# =============================================
# 환경별 플래그
# =============================================

variable "enable_ha" {
  description = "데이터베이스 HA 활성화 여부"
  type        = bool
  default     = false
}

variable "enable_nat_gateway" {
  description = "NAT Gateway 활성화 여부"
  type        = bool
  default     = false
}

variable "enable_proxy_nat_gateway" {
  description = "프록시 서브넷 전용 NAT Gateway 활성화 여부 (Squid VM 아웃바운드 고정 출구 IP)"
  type        = bool
  default     = false
}

variable "squid_enabled" {
  description = "Squid Proxy 및 Squid LB 활성화 여부"
  type        = bool
  default     = true
}

variable "enable_user_lb" {
  description = "User LB Terraform 관리 여부 (SCP LB API v1.2 deprecated로 인해 콘솔 수동 생성 권장, 기본값 false)"
  type        = bool
  default     = false
}

# =============================================
# SKE 클러스터 설정
# =============================================

variable "cluster_name" {
  description = "SKE 클러스터 이름"
  type        = string
}

variable "k8s_version" {
  description = "Kubernetes 버전 (형식: v1.33.5)"
  type        = string
  default     = "v1.33.5"
  validation {
    condition     = can(regex("^v?[0-9]+\\.[0-9]+(\\.[0-9]+)?$", var.k8s_version))
    error_message = "k8s_version은 '1.28' 또는 'v1.28.5' 형식이어야 합니다."
  }
}

variable "cluster_volume_id" {
  description = "SKE 클러스터 볼륨 ID"
  type        = string
  default     = ""
}

variable "default_keypair_name" {
  description = "SKE 노드 기본 키페어 이름"
  type        = string
  default     = "default-keypair"
}

variable "node_pools" {
  description = "노드 풀 설정 목록"
  type = list(object({
    name             = string
    node_count       = number
    node_spec        = string
    os_type          = optional(string, "ubuntu 24.04")
    image_os         = optional(string)
    image_os_version = optional(string)
    keypair_name     = optional(string)
    disk_size        = optional(number, 104) # SCP 최소 104GB
    disk_type        = optional(string, "SSD")
    auto_scale       = optional(bool, false)
    min_node_count   = optional(number, 1)
    max_node_count   = optional(number, 5)
    labels           = optional(map(string), {})
    taints = optional(list(object({
      key    = string
      value  = string
      effect = string
    })), [])
  }))
  default = []
}

# =============================================
# 데이터베이스 설정
# =============================================

variable "db_spec" {
  description = "데이터베이스 인스턴스 사양"
  type        = string
  default     = "db1v2m4"
}

variable "db_storage_size" {
  description = "데이터베이스 스토리지 크기 (GB)"
  type        = number
  default     = 100
}

variable "db_admin_password" {
  description = "DB 관리자 계정 비밀번호 (환경변수 TF_VAR_db_admin_password로 주입)"
  type        = string
  sensitive   = true
}

variable "redis_spec" {
  description = "Redis 인스턴스 사양"
  type        = string
  default     = "db1v2m4"
}

variable "epas_backup_retention_days" {
  description = "EPAS 백업 보존 일수"
  type        = number
  default     = 3
}

variable "redis_backup_retention_days" {
  description = "Redis 백업 보존 일수"
  type        = number
  default     = 1
}

variable "enable_epas" {
  description = "SCP DBaaS EPAS 클러스터 생성 여부 (false = CNPG on K8s 사용)"
  type        = bool
  default     = false
}

variable "enable_redis" {
  description = "SCP DBaaS Redis 클러스터 생성 여부 (false = Redis Operator on K8s 사용)"
  type        = bool
  default     = false
}

# =============================================
# Bastion / VM 설정
# =============================================

variable "bastion_spec" {
  description = "Bastion VM 서버 타입 (SCP 형식: s1v{cpu}m{mem}, 예: s1v2m4)"
  type        = string
  default     = "s1v2m4"
}

variable "bastion_keypair_name" {
  description = "Bastion VM SSH 키페어 이름 (미설정 시 '{environment}-bastion-keypair' 자동 생성)"
  type        = string
  default     = null
}

variable "bastion_image_id" {
  description = "Bastion VM 이미지 ID"
  type        = string
  default     = ""
}

variable "admin_cidr" {
  description = "관리자 접근 허용 CIDR 목록 (Bastion SSH)"
  type        = list(string)
  default     = []
}

variable "user_access_cidr" {
  description = "사용자(외부) 접근 허용 CIDR 목록 (CDN/WAF IP 범위 또는 특정 IP)"
  type        = list(string)
  default     = []
}

# =============================================
# Squid Proxy 설정
# =============================================

variable "ubuntu_image_id" {
  description = "Squid Proxy VM용 Ubuntu 이미지 ID"
  type        = string
  default     = ""
}

variable "squid_keypair_name" {
  description = "Squid Proxy VM SSH 키페어 이름 (미설정 시 '{environment}-squid-keypair' 자동 생성)"
  type        = string
  default     = null
}

variable "squid_spec" {
  description = "Squid Proxy VM 사양"
  type        = string
  default     = "s1v2m4"
}

# =============================================
# 방화벽 설정
# =============================================

variable "create_firewall" {
  description = "방화벽 리소스 생성 여부"
  type        = bool
  default     = false
}

variable "user_lb_ip" {
  description = "User LB IP 주소 (apply 1단계 후 콘솔에서 확인). 비어있으면 HTTPS 인바운드 규칙 미생성."
  type        = string
  default     = ""
}

# =============================================
# 프로덕션 보호 설정
# =============================================

variable "enable_deletion_protection" {
  description = "핵심 리소스의 삭제 방지 활성화 여부 (프로덕션에서 true)"
  type        = bool
  default     = false
}

