# 보안 모듈 변수 정의
# SCP 방화벽 및 보안 그룹 리소스 생성에 필요한 변수를 선언합니다.

variable "sg_name" {
  description = "보안 그룹 이름"
  type        = string
}

variable "environment" {
  description = "배포 환경 (dev, staging, prod)"
  type        = string
}

variable "description" {
  description = "보안 그룹 설명"
  type        = string
  default     = ""
}

variable "loggable" {
  description = "보안 그룹 로깅 활성화 여부 (로그 스토리지 미설정 시 false 필수)"
  type        = bool
  default     = false
}

# 인바운드 규칙 (외부 -> 내부)
variable "ingress_rules" {
  description = "인바운드 트래픽 허용 규칙 목록"
  type = list(object({
    description = optional(string, "")
    ethertype   = optional(string, "IPv4")
    protocol    = string # TCP, UDP, ICMP, ALL
    from_port   = optional(number, 0)
    to_port     = optional(number, 0)
    cidr_blocks = optional(list(string), [])
    sg_ids      = optional(list(string), [])
    priority    = optional(number, 100)
  }))
  default = []
}

# 아웃바운드 규칙 (내부 -> 외부)
variable "egress_rules" {
  description = "아웃바운드 트래픽 허용 규칙 목록"
  type = list(object({
    description = optional(string, "")
    ethertype   = optional(string, "IPv4")
    protocol    = string # TCP, UDP, ICMP, ALL
    from_port   = optional(number, 0)
    to_port     = optional(number, 0)
    cidr_blocks = optional(list(string), [])
    sg_ids      = optional(list(string), [])
    priority    = optional(number, 100)
  }))
  # 기본값은 빈 리스트 — 각 환경에서 필요한 규칙을 명시적으로 지정해야 합니다.
  # 최소 권한 원칙: 아웃바운드 규칙은 반드시 환경별 모듈 호출 시 주입하세요.
  default = []
}

variable "tags" {
  description = "모든 리소스에 적용할 공통 태그"
  type        = map(string)
  default     = {}
}
