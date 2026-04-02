# VPC 모듈 출력값
# 다른 모듈에서 참조할 수 있는 VPC 리소스의 핵심 정보를 출력합니다.

output "vpc_id" {
  description = "생성된 VPC의 ID"
  value       = samsungcloudplatformv2_vpc_vpc.main.id
}

output "vpc_name" {
  description = "생성된 VPC의 이름"
  value       = samsungcloudplatformv2_vpc_vpc.main.name
}

output "vpc_cidr" {
  description = "VPC의 CIDR 블록"
  value       = samsungcloudplatformv2_vpc_vpc.main.cidr
}

output "public_subnet_ids" {
  description = "퍼블릭 서브넷 ID 목록"
  value       = samsungcloudplatformv2_vpc_subnet.public[*].id
}

output "public_subnet_cidrs" {
  description = "퍼블릭 서브넷 CIDR 목록"
  value       = samsungcloudplatformv2_vpc_subnet.public[*].cidr
}

output "private_subnet_ids" {
  description = "프라이빗 서브넷 ID 목록"
  value       = samsungcloudplatformv2_vpc_subnet.private[*].id
}

output "private_subnet_cidrs" {
  description = "프라이빗 서브넷 CIDR 목록"
  value       = samsungcloudplatformv2_vpc_subnet.private[*].cidr
}

output "internet_gateway_id" {
  description = "Internet Gateway ID (비활성화 시 null)"
  value       = length(samsungcloudplatformv2_vpc_internet_gateway.main) > 0 ? samsungcloudplatformv2_vpc_internet_gateway.main[0].id : null
}

output "nat_gateway_id" {
  description = "NAT Gateway ID (비활성화 시 null)"
  value       = length(samsungcloudplatformv2_vpc_nat_gateway.main) > 0 ? samsungcloudplatformv2_vpc_nat_gateway.main[0].id : null
}

output "proxy_nat_gateway_id" {
  description = "프록시 서브넷 전용 NAT Gateway ID (비활성화 시 null)"
  value       = length(samsungcloudplatformv2_vpc_nat_gateway.proxy) > 0 ? samsungcloudplatformv2_vpc_nat_gateway.proxy[0].id : null
}

output "proxy_nat_public_ip" {
  description = "프록시 서브넷 전용 NAT Gateway 공인 IP (IGW 방화벽 등록용)"
  value       = length(samsungcloudplatformv2_vpc_publicip.proxy_nat) > 0 ? samsungcloudplatformv2_vpc_publicip.proxy_nat[0].publicip.ip_address : null
}

output "igw_firewall_id" {
  description = "Internet Gateway 방화벽 ID (방화벽 규칙 등록용)"
  value       = length(samsungcloudplatformv2_vpc_internet_gateway.main) > 0 ? samsungcloudplatformv2_vpc_internet_gateway.main[0].internet_gateway.firewall_id : null
}
