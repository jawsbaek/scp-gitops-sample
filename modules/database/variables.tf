# 데이터베이스 모듈 변수 정의
# SCP DBaaS (EPAS, Redis/Cachestore) 리소스 생성에 필요한 변수를 선언합니다.

variable "db_type" {
  description = "데이터베이스 종류 (epas, redis)"
  type        = string
  validation {
    condition     = contains(["epas", "redis"], var.db_type)
    error_message = "db_type은 epas, redis 중 하나여야 합니다."
  }
}

variable "db_name" {
  description = "데이터베이스 인스턴스 이름"
  type        = string
}

variable "db_spec" {
  description = "데이터베이스 인스턴스 사양 (예: db1v2m4, db1v4m16)"
  type        = string
}

variable "storage_size" {
  description = "데이터베이스 스토리지 크기 (GB)"
  type        = number
  default     = 100
}

variable "storage_type" {
  description = "스토리지 타입 (SSD, HDD)"
  type        = string
  default     = "SSD"
}

variable "subnet_id" {
  description = "데이터베이스가 배포될 서브넷 ID"
  type        = string
}

variable "environment" {
  description = "배포 환경 (dev, staging, prod)"
  type        = string
}

# 접근 제어 설정
variable "allowable_ip_addresses" {
  description = "DB 접근 허용 IP 목록 (VPC CIDR 등 명시 필수 - 전체 허용 금지)"
  type        = list(string)
  default     = []
}

# 고가용성/네트워크 설정
variable "enable_ha" {
  description = "고가용성(HA) 구성 활성화 여부 (프로덕션 환경 권장)"
  type        = bool
  default     = false
}

variable "enable_nat" {
  description = "NAT 활성화 여부"
  type        = bool
  default     = false
}

variable "instance_name_prefix" {
  description = "DB 인스턴스 이름 접두사"
  type        = string
  default     = "db"
}

variable "service_state" {
  description = "DB 서비스 상태 (예: RUNNING)"
  type        = string
  default     = "RUNNING"
}

variable "db_timezone" {
  description = "DB 타임존"
  type        = string
  default     = "Asia/Seoul"
}

# 엔진 버전 ID
variable "epas_engine_version_id" {
  description = "EPAS 엔진 버전 ID"
  type        = string
  default     = ""
}

variable "redis_engine_version_id" {
  description = "Redis(Cachestore) 엔진 버전 ID"
  type        = string
  default     = ""
}

# 공통 초기화 설정
# 포트 기준: EPAS=5444, MySQL=3306, Redis=6379
# db_type에 맞는 포트를 반드시 명시하세요 (기본값: EPAS 기준 5444)
variable "db_port" {
  description = "DB 서비스 포트 (EPAS: 5444, MySQL: 3306, Redis: 6379)"
  type        = number
  default     = 5444
}

variable "db_admin_username" {
  description = "DB 관리자 계정 이름"
  type        = string
  default     = "admin"
}

variable "db_admin_password" {
  description = "DB 관리자 계정 비밀번호 (환경변수 또는 Vault에서 주입 필수 - 코드 하드코딩 금지)"
  type        = string
  sensitive   = true
}

variable "db_encoding" {
  description = "DB 인코딩 (EPAS 전용)"
  type        = string
  default     = "UTF-8"
}

variable "db_locale" {
  description = "DB 로케일 (EPAS 전용)"
  type        = string
  default     = "C"
}

variable "epas_audit_enabled" {
  description = "EPAS Audit Log 활성화 여부"
  type        = bool
  default     = false
}

variable "redis_sentinel_port" {
  description = "Redis Sentinel 포트"
  type        = number
  default     = 26379
}

variable "redis_replica_count" {
  description = "Redis 레플리카 수"
  type        = number
  default     = 1
}

# 백업 설정
variable "backup_retention_days" {
  description = "백업 보존 기간 (일)"
  type        = number
  default     = 7
}

variable "backup_start_hour" {
  description = "백업 시작 시간(시)"
  type        = number
  default     = 2
}

variable "backup_frequency_minute" {
  description = "백업 주기(분)"
  type        = number
  default     = 1440
}

# 유지보수 설정
variable "use_maintenance_option" {
  description = "유지보수 옵션 사용 여부"
  type        = bool
  default     = false
}

variable "maintenance_start_day" {
  description = "유지보수 시작 요일 (예: SUN)"
  type        = string
  default     = "SUN"
}

variable "maintenance_start_time" {
  description = "유지보수 시작 시간 (예: 0100) — SCP는 0000(자정) 불허"
  type        = string
  default     = "0100"
}

variable "maintenance_period_hour" {
  description = "유지보수 기간(시간)"
  type        = string
  default     = "1"
}

# 고급 설정 (직접 지정 시 기본값 덮어쓰기)
variable "epas_init_config_option" {
  description = "EPAS init_config_option (고급 설정)"
  type        = any
  default     = null
}

variable "redis_init_config_option" {
  description = "Redis init_config_option (고급 설정)"
  type        = any
  default     = null
}

variable "db_instance_groups" {
  description = "DB instance_groups (고급 설정)"
  type        = any
  default     = null
}

variable "maintenance_option" {
  description = "DB maintenance_option (고급 설정)"
  type        = any
  default     = null
}

variable "tags" {
  description = "모든 리소스에 적용할 공통 태그"
  type        = map(string)
  default     = {}
}
