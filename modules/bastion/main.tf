# Bastion 모듈 - SCP 관리용 점프 서버
# 용도(bastion_type)에 따라 k8s-mgr 또는 db 전용 bastion VM을 퍼블릭 서브넷에 생성합니다.

terraform {
  required_version = ">= 1.11.0"
  required_providers {
    samsungcloudplatformv2 = {
      source = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
    }
  }
}

# Bastion 보안 그룹
resource "samsungcloudplatformv2_security_group_security_group" "bastion" {
  name        = "${var.environment}-bastion-${var.bastion_type}-sg"
  loggable    = false
  description = "${var.environment} 환경 ${var.bastion_type} Bastion 보안 그룹"

  tags = merge(var.tags, {
    Name        = "${var.environment}-bastion-${var.bastion_type}-sg"
    environment = var.environment
    Role        = "bastion-${var.bastion_type}"
    managed-by  = "terraform"
  })
}

# 관리자 IP에서 SSH 인바운드 허용 (CIDR별 개별 규칙)
resource "samsungcloudplatformv2_security_group_security_group_rule" "bastion_ssh_ingress" {
  for_each = toset(var.admin_cidr)

  security_group_id = samsungcloudplatformv2_security_group_security_group.bastion.id
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "TCP"
  port_range_min    = 22
  port_range_max    = 22
  description       = "관리자 CIDR에서 SSH 허용"
  remote_ip_prefix  = each.value

  depends_on = [samsungcloudplatformv2_security_group_security_group.bastion]
}

# 최소 권한 아웃바운드 규칙 (egress_rules 변수로 주입)
resource "samsungcloudplatformv2_security_group_security_group_rule" "bastion_egress" {
  for_each = {
    for idx, rule in var.egress_rules :
    "${rule.protocol}-${rule.from_port}-${rule.to_port}-${replace(rule.cidr, "/", "_")}" => rule
  }

  security_group_id = samsungcloudplatformv2_security_group_security_group.bastion.id
  direction         = "egress"
  ethertype         = "IPv4"
  protocol          = each.value.protocol
  port_range_min    = each.value.from_port
  port_range_max    = each.value.to_port
  description       = each.value.description
  remote_ip_prefix  = each.value.cidr

  depends_on = [samsungcloudplatformv2_security_group_security_group.bastion]
}

# Bastion Public IP
resource "samsungcloudplatformv2_vpc_publicip" "bastion" {
  type        = "IGW"
  description = "${var.environment} ${var.bastion_type} bastion Public IP"

  tags = merge(var.tags, {
    Name        = "${var.environment}-bastion-${var.bastion_type}-publicip"
    environment = var.environment
    Role        = "bastion-${var.bastion_type}"
    managed-by  = "terraform"
  })
}

# Bastion VM 인스턴스 (퍼블릭 서브넷 배치)
resource "samsungcloudplatformv2_virtualserver_server" "bastion" {
  name           = "${var.environment}-bastion-${var.bastion_type}"
  server_type_id = var.bastion_spec
  state          = "ACTIVE"
  image_id       = var.bastion_image_id != "" ? var.bastion_image_id : null
  keypair_name   = var.keypair_name

  networks = {
    "primary" = {
      subnet_id    = var.public_subnet_id
      public_ip_id = samsungcloudplatformv2_vpc_publicip.bastion.id
    }
  }

  boot_volume = {
    size                  = 16 # SCP 디스크: GB 단위, 8의 배수. 최솟값 16GB (2 units × 8GB)
    type                  = "SSD"
    delete_on_termination = true
  }

  security_groups = [samsungcloudplatformv2_security_group_security_group.bastion.id]

  tags = merge(var.tags, {
    Name        = "${var.environment}-bastion-${var.bastion_type}"
    environment = var.environment
    Role        = "bastion-${var.bastion_type}"
    managed-by  = "terraform"
  })

  depends_on = [samsungcloudplatformv2_security_group_security_group.bastion]
}
