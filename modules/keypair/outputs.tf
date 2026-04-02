output "name" {
  description = "생성된 키페어 이름"
  value       = samsungcloudplatformv2_virtualserver_keypair.keypair.name
}

output "private_key" {
  description = "생성된 키페어 PEM 개인키 (최초 생성 시에만 제공, 반드시 안전하게 보관)"
  value       = samsungcloudplatformv2_virtualserver_keypair.keypair.private_key
  sensitive   = true
}
