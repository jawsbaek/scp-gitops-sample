# Squid 프록시 모듈 출력값

output "vm_id" {
  description = "Squid 프록시 VM 인스턴스 ID"
  value       = samsungcloudplatformv2_virtualserver_server.squid.id
}

output "private_ip" {
  description = "Squid 프록시 VM 프라이빗 IP 주소 (고정 IP 미지정 시 null)"
  value       = samsungcloudplatformv2_virtualserver_server.squid.networks["primary"].fixed_ip
}

output "security_group_id" {
  description = "Squid 프록시 보안 그룹 ID"
  value       = samsungcloudplatformv2_security_group_security_group.squid.id
}

output "public_ip_id" {
  description = "Squid 프록시 Public IP 리소스 ID"
  value       = samsungcloudplatformv2_vpc_publicip.squid.id
}

output "public_ip_address" {
  description = "Squid 프록시 공인 IP 주소 (IGW 방화벽 egress 규칙 소스로 사용)"
  value       = samsungcloudplatformv2_vpc_publicip.squid.publicip.ip_address
}
