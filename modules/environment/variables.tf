# 환경 공유 모듈 변수 정의
# 모든 환경(dev/staging/prod)에서 공통으로 사용하는 변수를 선언합니다.

# =============================================
# 공통 설정
# =============================================

variable "region" {
  description = "SCP 리전 (예: kr-west1, kr-east1)"
  type        = string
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
  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "유효한 IPv4 CIDR 형식이어야 합니다 (예: 10.0.0.0/16)."
  }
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
# 서브넷 역할 매핑 (이름 기반 — 인덱스 버그 수정)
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
  description = "Squid 프록시 LB용 프라이빗 서브넷 이름 (빈 문자열이면 Squid LB 비활성화)"
  type        = string
  default     = ""
}

variable "k8s_node_subnet_names" {
  description = "K8s 노드가 배치될 서브넷 이름 목록 (멀티 AZ 지원)"
  type        = list(string)
  default     = []
}

# =============================================
# 네트워크 CIDR (보안 그룹 규칙용)
# =============================================

variable "k8s_cidr" {
  description = "K8s 서브넷 CIDR 또는 수퍼넷 (보안 그룹 규칙용)"
  type        = string
  validation {
    condition     = can(cidrhost(var.k8s_cidr, 0))
    error_message = "유효한 IPv4 CIDR 형식이어야 합니다 (예: 10.0.0.0/16)."
  }
}

variable "db_cidr" {
  description = "DB 서브넷 CIDR 또는 수퍼넷 (보안 그룹 규칙용)"
  type        = string
  validation {
    condition     = can(cidrhost(var.db_cidr, 0))
    error_message = "유효한 IPv4 CIDR 형식이어야 합니다 (예: 10.0.0.0/16)."
  }
}

variable "public_cidr" {
  description = "퍼블릭 서브넷 CIDR 또는 수퍼넷 (보안 그룹 규칙용)"
  type        = string
  validation {
    condition     = can(cidrhost(var.public_cidr, 0))
    error_message = "유효한 IPv4 CIDR 형식이어야 합니다 (예: 10.0.0.0/16)."
  }
}

variable "proxy_cidr" {
  description = "프록시 서브넷 CIDR (보안 그룹 규칙용)"
  type        = string
  validation {
    condition     = can(cidrhost(var.proxy_cidr, 0))
    error_message = "유효한 IPv4 CIDR 형식이어야 합니다 (예: 10.0.0.0/16)."
  }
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
  description = "프록시 서브넷 전용 NAT Gateway 활성화 여부 (Squid VM 아웃바운드 경로 확보)"
  type        = bool
  default     = false
}

variable "squid_enabled" {
  description = "Squid Proxy 및 Squid LB 활성화 여부"
  type        = bool
  default     = true
}

# =============================================
# SKE 클러스터 설정
# =============================================

variable "cluster_name" {
  description = "SKE 클러스터 이름"
  type        = string
}

variable "k8s_version" {
  description = "Kubernetes 버전"
  type        = string
  validation {
    condition     = can(regex("^v?[0-9]+\\.[0-9]+(\\.[0-9]+)?$", var.k8s_version))
    error_message = "k8s_version은 '1.28' 또는 'v1.28.5' 형식이어야 합니다."
  }
}

variable "node_pools" {
  description = "노드 풀 설정 목록"
  type        = any
}

variable "cluster_volume_id" {
  description = "SKE 클러스터 볼륨 ID"
  type        = string
  default     = ""
}

variable "default_keypair_name" {
  description = "SKE 노드 기본 키페어 이름"
  type        = string
}

# =============================================
# 데이터베이스 설정
# =============================================

variable "db_spec" {
  description = "데이터베이스 인스턴스 사양"
  type        = string
}

variable "db_storage_size" {
  description = "데이터베이스 스토리지 크기 (GB)"
  type        = number
}

variable "db_admin_password" {
  description = "DB 관리자 계정 비밀번호"
  type        = string
  sensitive   = true
}

variable "redis_spec" {
  description = "Redis 인스턴스 사양"
  type        = string
  default     = "db1v2m4"
}

variable "epas_engine_version_id" {
  description = "EPAS 엔진 버전 ID (data source로 자동 조회됨)"
  type        = string
  default     = ""
}

variable "redis_engine_version_id" {
  description = "Redis(Cachestore) 엔진 버전 ID (data source로 자동 조회됨)"
  type        = string
  default     = ""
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

# =============================================
# Bastion / VM 설정
# =============================================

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
}

variable "user_access_cidr" {
  description = "사용자(외부) 접근 허용 CIDR 목록"
  type        = list(string)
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

variable "bastion_spec" {
  description = "Bastion VM 서버 타입 (SCP 형식: s1v{cpu}m{mem})"
  type        = string
  default     = "s1v2m4"
}

variable "squid_spec" {
  description = "Squid Proxy VM 서버 타입 (SCP 형식: s1v{cpu}m{mem})"
  type        = string
  default     = "s1v2m4"
}

variable "enable_epas" {
  description = "SCP DBaaS EPAS 클러스터 생성 여부 (false = CNPG on K8s 사용)"
  type        = bool
  default     = true
}

variable "enable_redis" {
  description = "SCP DBaaS Redis 클러스터 생성 여부 (false = Redis Operator on K8s 사용)"
  type        = bool
  default     = true
}

# =============================================
# 보안 그룹 설정
# =============================================

# =============================================
# 방화벽 설정 (프로덕션 전용)
# =============================================

variable "create_firewall" {
  description = "방화벽 리소스 생성 여부"
  type        = bool
  default     = false
}


variable "user_lb_ip" {
  description = "User LB IP 주소 (apply 1단계 후 콘솔에서 확인하여 입력). 비어있으면 HTTPS 인바운드 규칙 미생성."
  type        = string
  default     = ""
}



variable "enable_user_lb" {
  description = "User LB Terraform 관리 여부 (SCP LB API v1.2 deprecated로 인해 콘솔 수동 생성 권장)"
  type        = bool
  default     = false
}
