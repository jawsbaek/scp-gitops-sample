# 로드 밸런서 모듈 출력값
# 다른 모듈에서 참조할 수 있는 LB 리소스의 핵심 정보를 출력합니다.

output "lb_id" {
  description = "생성된 로드 밸런서의 ID"
  value       = samsungcloudplatformv2_loadbalancer_loadbalancer.main.id
}

output "lb_ip" {
  description = "로드 밸런서 서비스 IP (배포 후 콘솔에서 확인)"
  value       = null
}

output "server_group_id" {
  description = "생성된 LB 서버 그룹의 ID"
  value       = samsungcloudplatformv2_loadbalancer_lb_server_group.main.id
}

output "lb_service_id" {
  description = "생성된 LB 리스너의 ID"
  value       = samsungcloudplatformv2_loadbalancer_lb_listener.main.id
}

output "lb_name" {
  description = "로드 밸런서 이름"
  value       = var.lb_name
}
