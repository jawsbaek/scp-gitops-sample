# VPC 모듈 - Samsung Cloud Platform (SCP) 네트워크 리소스
# SCP Provider v2를 사용하여 VPC, 서브넷, 게이트웨이, NAT을 생성합니다.

terraform {
  required_version = ">= 1.11.0"
  required_providers {
    samsungcloudplatformv2 = {
      source = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
    }
  }
}

# VPC 생성
resource "samsungcloudplatformv2_vpc_vpc" "main" {
  name        = var.vpc_name
  cidr        = var.vpc_cidr
  description = "${var.environment} 환경 VPC - ${var.vpc_name}"

  tags = merge(var.tags, {
    Name        = var.vpc_name
    environment = var.environment
    managed-by  = "terraform"
  })

  lifecycle {
    # 프로덕션 VPC 삭제 방지 (CLAUDE.md 보안 요구사항)
    # VPC 삭제 시 서브넷, SKE 클러스터, NAT Gateway 등 모든 하위 리소스에 영향
    # dev/staging 환경에서 삭제가 필요한 경우 이 값을 수동으로 false로 변경 필요
    prevent_destroy = true
  }
}

# 퍼블릭 서브넷 생성
resource "samsungcloudplatformv2_vpc_subnet" "public" {
  count = length(var.public_subnets)

  vpc_id      = samsungcloudplatformv2_vpc_vpc.main.id
  name        = var.public_subnets[count.index].name
  cidr        = var.public_subnets[count.index].cidr
  type        = "GENERAL"
  description = "퍼블릭 서브넷 - ${var.public_subnets[count.index].name}"

  tags = merge(var.tags, {
    Name        = var.public_subnets[count.index].name
    environment = var.environment
    Type        = "public"
    managed-by  = "terraform"
  })

  lifecycle {
    prevent_destroy = true
  }
}

# 프라이빗 서브넷 생성
resource "samsungcloudplatformv2_vpc_subnet" "private" {
  count = length(var.private_subnets)

  vpc_id      = samsungcloudplatformv2_vpc_vpc.main.id
  name        = var.private_subnets[count.index].name
  cidr        = var.private_subnets[count.index].cidr
  type        = "GENERAL"
  description = "프라이빗 서브넷 - ${var.private_subnets[count.index].name}"

  tags = merge(var.tags, {
    Name        = var.private_subnets[count.index].name
    environment = var.environment
    Type        = "private"
    managed-by  = "terraform"
  })

  lifecycle {
    prevent_destroy = true
  }
}

# Internet Gateway 생성 (퍼블릭 서브넷의 인터넷 연결)
resource "samsungcloudplatformv2_vpc_internet_gateway" "main" {
  count = var.enable_internet_gateway ? 1 : 0

  vpc_id            = samsungcloudplatformv2_vpc_vpc.main.id
  type              = var.internet_gateway_type
  firewall_enabled  = true
  firewall_loggable = false # 로깅 스토리지 미설정 시 false 필수
  description       = "${var.environment} 환경 Internet Gateway"

  tags = merge(var.tags, {
    Name        = "${var.vpc_name}-igw"
    environment = var.environment
    managed-by  = "terraform"
  })

  lifecycle {
    prevent_destroy = true
  }
}

# NAT Gateway 생성 (프라이빗 서브넷의 외부 통신)
# 첫 번째 퍼블릭 서브넷에 NAT Gateway를 배치합니다.
resource "samsungcloudplatformv2_vpc_publicip" "nat" {
  count = var.enable_nat_gateway && length(var.public_subnets) > 0 ? 1 : 0

  type        = var.public_ip_type
  description = "${var.environment} 환경 NAT Public IP"

  tags = merge(var.tags, {
    Name        = "${var.vpc_name}-nat-publicip"
    environment = var.environment
    managed-by  = "terraform"
  })

  lifecycle {
    prevent_destroy = true
  }
}

resource "samsungcloudplatformv2_vpc_nat_gateway" "main" {
  count = var.enable_nat_gateway && length(var.public_subnets) > 0 ? 1 : 0

  publicip_id = samsungcloudplatformv2_vpc_publicip.nat[0].id
  subnet_id   = samsungcloudplatformv2_vpc_subnet.public[0].id
  description = "${var.environment} 환경 NAT Gateway"

  tags = merge(var.tags, {
    Name        = "${var.vpc_name}-nat-gw"
    environment = var.environment
    managed-by  = "terraform"
  })

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [samsungcloudplatformv2_vpc_internet_gateway.main]
}

# 프록시 서브넷 전용 NAT Gateway (Squid VM 아웃바운드 고정 출구 IP)
# 삼성 정책: IGW 방화벽에 NAT GW 공인 IP를 등록하여 출구 IP를 고정·관리합니다.
resource "samsungcloudplatformv2_vpc_publicip" "proxy_nat" {
  count = var.enable_proxy_nat_gateway && length(var.public_subnets) > 0 ? 1 : 0

  type        = var.public_ip_type
  description = "${var.environment} 환경 프록시 서브넷 전용 NAT Public IP"

  tags = merge(var.tags, {
    Name        = "${var.vpc_name}-proxy-nat-publicip"
    environment = var.environment
    managed-by  = "terraform"
  })

  lifecycle {
    prevent_destroy = true
  }
}

resource "samsungcloudplatformv2_vpc_nat_gateway" "proxy" {
  count = var.enable_proxy_nat_gateway && length(var.public_subnets) > 0 ? 1 : 0

  publicip_id = samsungcloudplatformv2_vpc_publicip.proxy_nat[0].id
  subnet_id   = samsungcloudplatformv2_vpc_subnet.public[0].id
  description = "${var.environment} 환경 프록시 서브넷 전용 NAT Gateway"

  tags = merge(var.tags, {
    Name        = "${var.vpc_name}-proxy-nat-gw"
    environment = var.environment
    managed-by  = "terraform"
  })

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [samsungcloudplatformv2_vpc_internet_gateway.main]
}
