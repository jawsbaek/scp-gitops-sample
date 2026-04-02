# SKE 클러스터 모듈 변수 정의
# Samsung Kubernetes Engine (SKE) 클러스터 생성에 필요한 모든 변수를 선언합니다.

variable "cluster_name" {
  description = "SKE 클러스터 이름"
  type        = string
}

variable "k8s_version" {
  description = "Kubernetes 버전 (예: 1.28, 1.29)"
  type        = string
  default     = "v1.33.5"

  validation {
    condition     = can(regex("^v?[0-9]+\\.[0-9]+(\\.[0-9]+)?$", var.k8s_version))
    error_message = "k8s_version은 '1.28' 또는 'v1.28.5' 형식이어야 합니다."
  }
}

variable "environment" {
  description = "배포 환경 (dev, staging, prod)"
  type        = string
}

variable "vpc_id" {
  description = "클러스터가 배포될 VPC ID"
  type        = string
}

variable "subnet_id" {
  description = "클러스터 컨트롤 플레인이 위치할 서브넷 ID"
  type        = string
}

variable "security_group_id_list" {
  description = "클러스터에 적용할 보안 그룹 ID 목록"
  type        = list(string)
  default     = []
}

variable "cluster_volume_id" {
  description = "클러스터 볼륨 ID"
  type        = string
  default     = ""
}

# 노드 풀 설정
variable "node_pools" {
  description = "노드 풀 설정 목록"
  type = list(object({
    name             = string
    node_count       = number
    node_spec        = string # 예: s1v4m16, s1v8m32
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
}

variable "authorized_ip_ranges" {
  description = "API 서버 접근이 허용된 IP CIDR 목록"
  type        = list(string)
  default     = []
}

variable "default_keypair_name" {
  description = "노드 풀 기본 키페어 이름"
  type        = string
  default     = "default-keypair"
}

variable "node_auto_recovery" {
  description = "노드 자동 복구 활성화 여부"
  type        = bool
  default     = true
}

variable "logging_enabled" {
  description = "클러스터 로깅 활성화 여부"
  type        = bool
  default     = true
}

variable "monitoring_enabled" {
  description = "클러스터 모니터링 활성화 여부"
  type        = bool
  default     = true
}

variable "tags" {
  description = "모든 리소스에 적용할 공통 태그"
  type        = map(string)
  default     = {}
}
