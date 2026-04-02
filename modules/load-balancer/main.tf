# 로드 밸런서 모듈 - Samsung Cloud Platform (SCP) Load Balancer 리소스
# SCP Provider v2를 사용하여 LB, 서버 그룹, LB 리스너, 멤버를 생성합니다.

terraform {
  required_version = ">= 1.11.0"
  required_providers {
    samsungcloudplatformv2 = {
      source = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
    }
  }
}

# =============================================
# Load Balancer 생성
# =============================================
resource "samsungcloudplatformv2_loadbalancer_loadbalancer" "main" {
  loadbalancer_create = {
    name        = var.lb_name
    vpc_id      = var.vpc_id
    subnet_id   = var.subnet_id
    layer_type  = var.lb_layer
    description = "${var.environment} 환경 로드 밸런서 - ${var.lb_name}"
  }
}

# =============================================
# LB ACTIVE 상태 대기 (SCP Provider race condition 방지)
# LB create 후 즉시 서버그룹/리스너를 생성하면 CREATING 상태에서
# 충돌이 발생하여 LB가 ERROR로 전환됩니다. 60초 대기로 방지합니다.
# =============================================
resource "time_sleep" "wait_for_lb_active" {
  create_duration = "90s"
  depends_on      = [samsungcloudplatformv2_loadbalancer_loadbalancer.main]
}

# =============================================
# LB 서버 그룹 생성
# 트래픽을 분산할 백엔드 서버 그룹을 정의합니다.
# =============================================
resource "samsungcloudplatformv2_loadbalancer_lb_server_group" "main" {
  lb_server_group_create = {
    name        = var.server_group_name
    protocol    = var.server_group_protocol
    lb_method   = var.lb_algorithm
    vpc_id      = var.vpc_id
    subnet_id   = var.server_group_subnet_id != "" ? var.server_group_subnet_id : var.subnet_id
    description = "${var.environment} 환경 서버 그룹 - ${var.server_group_name}"
    tags = merge(var.tags, {
      Name        = var.server_group_name
      environment = var.environment
      managed-by  = "terraform"
    })
  }

  depends_on = [time_sleep.wait_for_lb_active]
}

# =============================================
# LB 리스너 생성
# 로드 밸런서의 수신 포트 및 프로토콜을 정의합니다.
# =============================================
resource "samsungcloudplatformv2_loadbalancer_lb_listener" "main" {
  lb_listener_create = {
    name                  = "${var.lb_name}-listener"
    loadbalancer_id       = samsungcloudplatformv2_loadbalancer_loadbalancer.main.id
    server_group_id       = samsungcloudplatformv2_loadbalancer_lb_server_group.main.id
    protocol              = var.lb_service_protocol
    service_port          = var.lb_service_port
    routing_action        = "LB_SERVER_GROUP"
    session_duration_time = var.lb_session_duration_time
    description           = "${var.environment} 환경 LB 리스너 (포트: ${var.lb_service_port}, 프로토콜: ${var.lb_service_protocol})"
  }

  depends_on = [
    samsungcloudplatformv2_loadbalancer_loadbalancer.main,
    samsungcloudplatformv2_loadbalancer_lb_server_group.main,
    time_sleep.wait_for_server_group_active,
  ]
}

# 서버 그룹 등록 후 LB가 ACTIVE로 돌아올 때까지 대기
resource "time_sleep" "wait_for_server_group_active" {
  create_duration = "60s"
  depends_on      = [samsungcloudplatformv2_loadbalancer_lb_server_group.main]
}

# =============================================
# LB 서버 그룹 멤버 등록
# for_each를 사용하여 여러 멤버를 동적으로 등록합니다.
# =============================================
resource "samsungcloudplatformv2_loadbalancer_lb_member" "members" {
  for_each = { for idx, m in var.server_members : tostring(idx) => m }

  lb_server_group_id = samsungcloudplatformv2_loadbalancer_lb_server_group.main.id
  lb_member_create = {
    server_id  = each.value.server_id
    ip_address = each.value.ip_address
    port       = each.value.port
    weight     = each.value.weight
  }

  depends_on = [samsungcloudplatformv2_loadbalancer_lb_server_group.main]
}
