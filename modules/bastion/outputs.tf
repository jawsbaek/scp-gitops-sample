# Bastion 모듈 출력값

output "bastion_id" {
  description = "Bastion VM 인스턴스 ID"
  value       = samsungcloudplatformv2_virtualserver_server.bastion.id
}

output "bastion_public_ip" {
  description = "Bastion Public IP 주소"
  value       = samsungcloudplatformv2_vpc_publicip.bastion.publicip.ip_address
}

output "bastion_security_group_id" {
  description = "Bastion 보안 그룹 ID"
  value       = samsungcloudplatformv2_security_group_security_group.bastion.id
}
