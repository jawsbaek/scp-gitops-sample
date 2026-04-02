# Squid 프록시 모듈 변수 정의

variable "environment" {
  description = "배포 환경 (dev, staging, prod)"
  type        = string
}

variable "public_subnet_id" {
  description = "Squid VM을 배치할 퍼블릭 서브넷 ID"
  type        = string
}

variable "keypair_name" {
  description = "Squid VM SSH 키페어 이름"
  type        = string
}

variable "ubuntu_image_id" {
  description = "Ubuntu 24.04 기본 이미지 ID (SCP 플랫폼 이미지 ID, Squid는 user_data로 자동 설치)"
  type        = string
}

variable "admin_cidr" {
  description = "SSH 접근을 허용할 관리자 CIDR 목록"
  type        = list(string)
  default     = []
}

variable "vpc_cidr" {
  description = "Squid 프록시 접근을 허용할 VPC CIDR (예: 10.0.0.0/16)"
  type        = string
  default     = "10.0.0.0/16"
}

variable "allowed_cidrs" {
  description = "Squid 프록시 포트(43128) 인바운드 허용 CIDR 목록 (Squid LB 서브넷 등 특정 대역만 허용)"
  type        = list(string)
  default     = []
}

variable "squid_spec" {
  description = "Squid VM 사양 (예: s1v2m4)"
  type        = string
  default     = "s1v2m4"
}

variable "squid_port" {
  description = "Squid 프록시 수신 포트"
  type        = number
  default     = 43128
}

variable "allowed_ips" {
  description = "IP 기반 Squid ACL 허용 목록 (도메인 해석 없이 IP/CIDR 직접 허용). CTEM·Infobank 등 IP 고정 서비스에 사용."
  type        = list(string)
  default     = []
}

variable "egress_ip_rules" {
  description = "Squid VM SG 아웃바운드 규칙 (삼성 정책: 0.0.0.0/0 금지 — IP/CIDR 명시 필수). HTTP·HTTPS·DNS·CTEM 등 모든 아웃바운드를 여기에 정의."
  type = list(object({
    port_min    = number
    port_max    = number
    protocol    = string
    cidr        = string
    description = string
  }))
  default = []
}

variable "tags" {
  description = "리소스에 적용할 공통 태그"
  type        = map(string)
  default     = {}
}

variable "dns_nameservers" {
  description = "Squid VM이 사용할 DNS 서버 목록 (순서대로 적용)"
  type        = list(string)
  default     = ["169.254.169.253"]
}

variable "allowed_domains" {
  description = "Squid 프록시를 통해 허용할 외부 목적지 도메인 목록 (화이트리스트). 앞에 .을 붙이면 서브도메인 포함."
  type        = list(string)
  default = [
    # GitHub - 소스코드, GitHub Actions, GitHub Container Registry
    "github.com",
    ".github.com",
    ".githubusercontent.com",
    ".githubassets.com",
    "ghcr.io",
    ".ghcr.io",

    # Docker Hub - 컨테이너 이미지
    ".docker.io",
    ".docker.com",
    "registry-1.docker.io",
    "auth.docker.io",
    "index.docker.io",
    "production.cloudflare.docker.com",

    # SigNoz - Helm Chart 저장소
    "charts.signoz.io",

    # Helm - 패키지 매니저
    ".helm.sh",
    "charts.helm.sh",
    "get.helm.sh",

    # Kubernetes 공식 레지스트리
    "registry.k8s.io",
    ".k8s.io",
    "pkg.dev",
    ".pkg.dev",

    # Python 패키지 (pip)
    "pypi.org",
    "files.pythonhosted.org",

    # Node.js 패키지 (npm)
    "registry.npmjs.org",

    # SCP API 엔드포인트
    "service.example-cloud.com",
    "iam.example-cloud.com",
    "object-store.kr-west1.example-cloud.com",

    # Ubuntu 패키지 업데이트
    "archive.ubuntu.com",
    "security.ubuntu.com",
    "deb.debian.org",

    # OpenTofu / Terraform 프로바이더 다운로드
    "releases.hashicorp.com",
    "registry.terraform.io",
    "objects.githubusercontent.com",

    # cert-manager (Let's Encrypt ACME)
    "acme-v02.api.letsencrypt.org",
    "acme-staging-v02.api.letsencrypt.org",
  ]
}
