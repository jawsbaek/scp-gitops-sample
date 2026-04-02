# 로드 밸런서 모듈 변수 정의
# SCP Load Balancer 리소스 생성에 필요한 모든 변수를 선언합니다.

variable "lb_name" {
  description = "로드 밸런서 이름"
  type        = string
}

variable "lb_algorithm" {
  description = "LB 서버 그룹 알고리즘"
  type        = string
  default     = "ROUND_ROBIN"
  validation {
    condition     = contains(["ROUND_ROBIN", "LEAST_CONNECTION", "IP_HASH", "WEIGHTED_ROUND_ROBIN", "WEIGHTED_LEAST_CONNECTION"], var.lb_algorithm)
    error_message = "lb_algorithm은 ROUND_ROBIN, LEAST_CONNECTION, IP_HASH, WEIGHTED_ROUND_ROBIN, WEIGHTED_LEAST_CONNECTION 중 하나여야 합니다."
  }
}

variable "lb_layer" {
  description = "LB 레이어 타입 (L4: TCP/UDP, L7: HTTP/HTTPS)"
  type        = string
  default     = "L4"
  validation {
    condition     = contains(["L4", "L7"], var.lb_layer)
    error_message = "lb_layer는 L4 또는 L7이어야 합니다."
  }
}

variable "vpc_id" {
  description = "로드 밸런서가 배포될 VPC ID"
  type        = string
}

variable "subnet_id" {
  description = "로드 밸런서가 배포될 서브넷 ID (frontend)"
  type        = string
}

variable "server_group_subnet_id" {
  description = "서버 그룹 서브넷 ID (backend 노드가 위치한 서브넷). 비어있으면 subnet_id와 동일하게 사용."
  type        = string
  default     = ""
}

variable "environment" {
  description = "배포 환경 (dev, staging, prod)"
  type        = string
}

# =============================================
# 서버 그룹 설정
# =============================================

variable "server_group_name" {
  description = "LB 서버 그룹 이름"
  type        = string
}

variable "server_group_protocol" {
  description = "서버 그룹 프로토콜 (HTTP, HTTPS, TCP)"
  type        = string
  default     = "HTTP"
  validation {
    condition     = contains(["HTTP", "HTTPS", "TCP"], var.server_group_protocol)
    error_message = "server_group_protocol은 HTTP, HTTPS, TCP 중 하나여야 합니다."
  }
}

# =============================================
# LB 서비스 설정
# =============================================

variable "lb_service_port" {
  description = "LB 서비스 수신 포트 (HTTP 80 사용 금지 - HTTPS 443 권장)"
  type        = number
  default     = 443
}

variable "lb_session_duration_time" {
  description = "LB 세션 유지 시간 (초). L4 프로토콜 필수 값 (기본 360초)"
  type        = number
  default     = 360
}

variable "lb_service_protocol" {
  description = "LB 서비스 프로토콜 (HTTP, HTTPS, TCP) - HTTP 단독 사용 금지"
  type        = string
  default     = "HTTPS"
  validation {
    condition     = contains(["HTTP", "HTTPS", "TCP"], var.lb_service_protocol)
    error_message = "lb_service_protocol은 HTTP, HTTPS, TCP 중 하나여야 합니다."
  }
}

variable "tags" {
  description = "모든 리소스에 적용할 공통 태그"
  type        = map(string)
  default     = {}
}

# =============================================
# 서버 그룹 멤버 설정
# =============================================

variable "server_members" {
  description = "LB 서버 그룹에 등록할 멤버 목록"
  type = list(object({
    server_id  = string
    ip_address = string
    port       = number
    weight     = optional(number, 1)
  }))
  default = []
}
