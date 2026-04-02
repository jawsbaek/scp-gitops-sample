# Squid 프록시 모듈 - SCP 퍼블릭 서브넷에 Squid 포워드 프록시 서버 생성
# VPC 내부 리소스가 외부 인터넷에 접근할 때 Squid를 통해 라우팅합니다.

terraform {
  required_version = ">= 1.11.0"
  required_providers {
    samsungcloudplatformv2 = {
      source = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
    }
  }
}

# Squid 프록시 보안 그룹
resource "samsungcloudplatformv2_security_group_security_group" "squid" {
  name        = "${var.environment}-squid-sg"
  loggable    = false
  description = "${var.environment} 환경 Squid 포워드 프록시 보안 그룹"

  tags = merge(var.tags, {
    Name        = "${var.environment}-squid-sg"
    environment = var.environment
    Role        = "squid-proxy"
    managed-by  = "terraform"
  })
}

# 허용된 CIDR에서 Squid 프록시 포트(43128) 인바운드 허용 (Squid LB 서브넷 등 최소 권한)
resource "samsungcloudplatformv2_security_group_security_group_rule" "squid_proxy_ingress" {
  for_each = toset(var.allowed_cidrs)

  security_group_id = samsungcloudplatformv2_security_group_security_group.squid.id
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "TCP"
  port_range_min    = var.squid_port
  port_range_max    = var.squid_port
  description       = "허용된 CIDR(${each.value})에서 Squid 프록시 포트 허용"
  remote_ip_prefix  = each.value

  depends_on = [samsungcloudplatformv2_security_group_security_group.squid]
}

# 관리자 CIDR에서 SSH 인바운드 허용 (CIDR별 개별 규칙)
resource "samsungcloudplatformv2_security_group_security_group_rule" "squid_ssh_ingress" {
  for_each = toset(var.admin_cidr)

  security_group_id = samsungcloudplatformv2_security_group_security_group.squid.id
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "TCP"
  port_range_min    = 22
  port_range_max    = 22
  description       = "관리자 CIDR에서 SSH 허용"
  remote_ip_prefix  = each.value

  depends_on = [samsungcloudplatformv2_security_group_security_group.squid]
}

# Squid VM 아웃바운드: IP/CIDR 명시 규칙 (삼성 정책: 0.0.0.0/0 금지)
# HTTP·HTTPS·DNS·CTEM 등 모든 아웃바운드를 var.egress_ip_rules 목록으로 관리
resource "samsungcloudplatformv2_security_group_security_group_rule" "squid_egress_ip" {
  for_each = {
    for r in var.egress_ip_rules : "${r.cidr}-${r.protocol}-${r.port_min}" => r
  }

  security_group_id = samsungcloudplatformv2_security_group_security_group.squid.id
  direction         = "egress"
  ethertype         = "IPv4"
  protocol          = each.value.protocol
  port_range_min    = each.value.port_min
  port_range_max    = each.value.port_max
  description       = each.value.description
  remote_ip_prefix  = each.value.cidr

  depends_on = [samsungcloudplatformv2_security_group_security_group.squid]
}

# Squid 프록시 Public IP
resource "samsungcloudplatformv2_vpc_publicip" "squid" {
  type        = "IGW"
  description = "${var.environment} Squid 프록시 Public IP"

  tags = merge(var.tags, {
    Name        = "${var.environment}-squid-proxy-publicip"
    environment = var.environment
    Role        = "squid-proxy"
    managed-by  = "terraform"
  })
}

# Squid 설치 및 설정 스크립트 (Ubuntu 24.04 cloud-init)
locals {
  # 허용 도메인 목록을 Squid ACL 형식으로 변환
  # 예: ".github.com" → "acl allowed_domains dstdomain .github.com"
  allowed_domains_acl = join("\n    ", [
    for domain in var.allowed_domains :
    "acl allowed_domains dstdomain ${domain}"
  ])

  # 허용 IP 목록을 Squid ACL 형식으로 변환 (IP 직접 지정, 도메인 해석 불필요)
  allowed_ips_acl = length(var.allowed_ips) > 0 ? join("\n    ", [
    for ip in var.allowed_ips : "acl allowed_ips dst ${ip}"
  ]) : "# IP 기반 화이트리스트 없음"

  # egress_ip_rules에서 80/443/53 외 비표준 TCP 포트 추출 → Safe_ports / SSL_ports ACL 자동 생성
  extra_ports_unique   = distinct([for r in var.egress_ip_rules : r.port_min if !contains([80, 443, 53], r.port_min) && r.protocol == "TCP"])
  extra_ports_safe_acl = join("\n    ", [for port in local.extra_ports_unique : "acl Safe_ports port ${port}"])
  extra_ports_ssl_acl  = join("\n    ", [for port in local.extra_ports_unique : "acl SSL_ports port ${port}"])

  squid_user_data = <<-EOT
    #!/bin/bash
    set -e

    # 패키지 업데이트 및 Squid 설치
    apt-get update -y
    apt-get install -y squid

    # Squid 설정 파일 생성
    cat > /etc/squid/squid.conf << 'SQUIDCONF'
    # =============================================
    # Squid 포워드 프록시 설정 (도메인 화이트리스트)
    # VPC 내부 클라이언트 → Squid → Internet Gateway
    # 허용 목적지: ${join(", ", var.allowed_domains)}
    # =============================================

    http_port ${var.squid_port}

    # ── 포트 ACL ──────────────────────────────
    acl SSL_ports port 443
    acl Safe_ports port 80
    acl Safe_ports port 443
    ${local.extra_ports_safe_acl}
    ${local.extra_ports_ssl_acl}
    acl CONNECT method CONNECT

    # ── 출처 ACL: VPC 내부 클라이언트만 허용 ──
    acl localnet src ${var.vpc_cidr}

    # ── 목적지 ACL: 허용 도메인 화이트리스트 ──
    ${local.allowed_domains_acl}

    # ── 목적지 ACL: 허용 IP 직접 지정 (CTEM·Infobank 등 고정 IP 서비스) ──
    ${local.allowed_ips_acl}

    # ── 접근 제어 (순서 중요) ─────────────────
    # 1. 비정상 포트 차단
    http_access deny !Safe_ports
    http_access deny CONNECT !SSL_ports

    # 2. IP 기반 직접 허용 (도메인 해석 불필요 — CTEM·Infobank·SCP API 등)
    ${length(var.allowed_ips) > 0 ? "http_access allow localnet allowed_ips" : "# IP 화이트리스트 없음 (allowed_ips 미설정)"}

    # 3. VPC 내부 클라이언트 + 허용 도메인만 통과
    http_access allow localnet allowed_domains

    # 4. localhost 허용 (헬스체크 등)
    http_access allow localhost

    # 5. 나머지 모두 차단 (허용 목록 외 도메인·IP)
    http_access deny all

    # ── 캐시 설정 ────────────────────────────
    cache_mem 256 MB
    maximum_object_size 100 MB
    cache_dir ufs /var/spool/squid 1000 16 256

    # ── 로깅 ─────────────────────────────────
    access_log /var/log/squid/access.log squid
    cache_log /var/log/squid/cache.log

    # ── DNS ──────────────────────────────────
    dns_nameservers ${join(" ", var.dns_nameservers)}

    # ── 연결 타임아웃 ─────────────────────────
    connect_timeout 60 seconds
    request_timeout 300 seconds
    SQUIDCONF

    # Squid 캐시 디렉토리 초기화 및 서비스 시작
    squid -z
    systemctl enable squid
    systemctl restart squid
  EOT
}

# Squid 프록시 VM 인스턴스 (퍼블릭 서브넷 배치)
# Ubuntu 24.04 기본 이미지에 user_data로 Squid를 설치합니다.
resource "samsungcloudplatformv2_virtualserver_server" "squid" {
  name           = "${var.environment}-squid-proxy"
  server_type_id = var.squid_spec
  state          = "ACTIVE"
  image_id       = var.ubuntu_image_id
  keypair_name   = var.keypair_name

  # Ubuntu 24.04 부팅 시 Squid 자동 설치 및 설정
  user_data = base64encode(local.squid_user_data)

  networks = {
    "primary" = {
      subnet_id    = var.public_subnet_id
      public_ip_id = samsungcloudplatformv2_vpc_publicip.squid.id
    }
  }

  boot_volume = {
    size                  = 16 # SCP 디스크: GB 단위, 8의 배수. 최솟값 16GB (2 units × 8GB)
    type                  = "SSD"
    delete_on_termination = true
  }

  security_groups = [samsungcloudplatformv2_security_group_security_group.squid.id]

  tags = merge(var.tags, {
    Name        = "${var.environment}-squid-proxy"
    environment = var.environment
    Role        = "squid-proxy"
    managed-by  = "terraform"
  })

  depends_on = [samsungcloudplatformv2_security_group_security_group.squid]
}
