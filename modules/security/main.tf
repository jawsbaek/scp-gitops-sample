# 보안 모듈 - SCP 보안 그룹
# SCP Provider v2를 사용하여 보안 그룹 리소스를 생성합니다.

terraform {
  required_version = ">= 1.11.0"
  required_providers {
    samsungcloudplatformv2 = {
      source = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
    }
  }
}

# =============================================
# 보안 그룹 생성
# =============================================
resource "samsungcloudplatformv2_security_group_security_group" "main" {
  name        = var.sg_name
  loggable    = var.loggable
  description = var.description != "" ? var.description : "${var.environment} 환경 보안 그룹 - ${var.sg_name}"

  tags = merge(var.tags, {
    Name        = var.sg_name
    environment = var.environment
    managed-by  = "terraform"
  })
}

# =============================================
# 규칙 × CIDR 확장 (다중 CIDR 지원)
# =============================================
locals {
  # 인바운드: CIDR이 있으면 CIDR별로, 없으면 SG 기반으로 각각 1개 규칙 생성
  ingress_rules_flat = {
    for pair in flatten([
      for i, rule in var.ingress_rules :
      length(rule.cidr_blocks) > 0
      ? [
        for j, cidr in rule.cidr_blocks : {
          key              = "${i}-${j}"
          ethertype        = rule.ethertype
          protocol         = rule.protocol
          from_port        = rule.from_port
          to_port          = rule.to_port
          description      = rule.description
          remote_ip_prefix = cidr
          remote_group_id  = null
        }
      ]
      : [
        {
          key              = "${i}-0"
          ethertype        = rule.ethertype
          protocol         = rule.protocol
          from_port        = rule.from_port
          to_port          = rule.to_port
          description      = rule.description
          remote_ip_prefix = null
          remote_group_id  = length(rule.sg_ids) > 0 ? rule.sg_ids[0] : null
        }
      ]
    ]) : pair.key => pair
  }

  # 아웃바운드: 동일한 방식으로 확장
  egress_rules_flat = {
    for pair in flatten([
      for i, rule in var.egress_rules :
      length(rule.cidr_blocks) > 0
      ? [
        for j, cidr in rule.cidr_blocks : {
          key              = "${i}-${j}"
          ethertype        = rule.ethertype
          protocol         = rule.protocol
          from_port        = rule.from_port
          to_port          = rule.to_port
          description      = rule.description
          remote_ip_prefix = cidr
          remote_group_id  = null
        }
      ]
      : [
        {
          key              = "${i}-0"
          ethertype        = rule.ethertype
          protocol         = rule.protocol
          from_port        = rule.from_port
          to_port          = rule.to_port
          description      = rule.description
          remote_ip_prefix = null
          remote_group_id  = length(rule.sg_ids) > 0 ? rule.sg_ids[0] : null
        }
      ]
    ]) : pair.key => pair
  }
}

# =============================================
# 인바운드 보안 그룹 규칙
# =============================================
resource "samsungcloudplatformv2_security_group_security_group_rule" "ingress" {
  for_each = local.ingress_rules_flat

  security_group_id = samsungcloudplatformv2_security_group_security_group.main.id
  direction         = "ingress"
  ethertype         = each.value.ethertype
  # SCP는 ALL 미지원 → null(모든 프로토콜) 변환, 허용값: tcp/udp/icmp(소문자)
  protocol       = each.value.protocol == "ALL" ? null : lower(each.value.protocol)
  port_range_min = each.value.protocol == "ALL" ? null : (each.value.from_port == 0 ? null : each.value.from_port)
  port_range_max = each.value.protocol == "ALL" ? null : (each.value.to_port == 0 ? null : each.value.to_port)
  description    = each.value.description

  # CIDR 기반 규칙 (다중 CIDR 지원)
  remote_ip_prefix = each.value.remote_ip_prefix

  # 보안 그룹 기반 규칙
  remote_group_id = each.value.remote_group_id

  depends_on = [samsungcloudplatformv2_security_group_security_group.main]
}

# =============================================
# 아웃바운드 보안 그룹 규칙
# =============================================
resource "samsungcloudplatformv2_security_group_security_group_rule" "egress" {
  for_each = local.egress_rules_flat

  security_group_id = samsungcloudplatformv2_security_group_security_group.main.id
  direction         = "egress"
  ethertype         = each.value.ethertype
  # SCP는 ALL 미지원 → null(모든 프로토콜) 변환, 허용값: tcp/udp/icmp(소문자)
  protocol       = each.value.protocol == "ALL" ? null : lower(each.value.protocol)
  port_range_min = each.value.protocol == "ALL" ? null : (each.value.from_port == 0 ? null : each.value.from_port)
  port_range_max = each.value.protocol == "ALL" ? null : (each.value.to_port == 0 ? null : each.value.to_port)
  description    = each.value.description

  # CIDR 기반 규칙 (다중 CIDR 지원)
  remote_ip_prefix = each.value.remote_ip_prefix

  # 보안 그룹 기반 규칙
  remote_group_id = each.value.remote_group_id

  depends_on = [samsungcloudplatformv2_security_group_security_group.main]
}
