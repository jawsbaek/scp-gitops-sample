# 환경 공통 출력값
# 배포 후 참조할 주요 리소스 정보를 출력합니다.

# =============================================
# VPC 출력값
# =============================================

output "vpc_id" {
  description = "VPC ID"
  value       = module.environment.vpc_id
}

output "vpc_cidr" {
  description = "VPC CIDR"
  value       = module.environment.vpc_cidr
}

output "public_subnet_ids" {
  description = "퍼블릭 서브넷 ID 목록"
  value       = module.environment.public_subnet_ids
}

output "private_subnet_ids" {
  description = "프라이빗 서브넷 ID 목록"
  value       = module.environment.private_subnet_ids
}

output "nat_gateway_id" {
  description = "NAT Gateway ID"
  value       = module.environment.nat_gateway_id
}

# =============================================
# SKE 클러스터 출력값
# =============================================

output "cluster_id" {
  description = "SKE 클러스터 ID"
  value       = module.environment.cluster_id
}

output "cluster_name" {
  description = "SKE 클러스터 이름"
  value       = module.environment.cluster_name
}

output "k8s_version" {
  description = "배포된 Kubernetes 버전"
  value       = module.environment.k8s_version
}

# =============================================
# 데이터베이스 출력값
# =============================================

output "epas_id" {
  description = "EPAS 인스턴스 ID"
  value       = module.environment.epas_id
}

output "epas_endpoint" {
  description = "EPAS 데이터베이스 엔드포인트"
  value       = module.environment.epas_endpoint
}

output "epas_port" {
  description = "EPAS 데이터베이스 포트"
  value       = module.environment.epas_port
}

output "redis_id" {
  description = "Redis 인스턴스 ID"
  value       = module.environment.redis_id
}

output "redis_endpoint" {
  description = "Redis 캐시 엔드포인트"
  value       = module.environment.redis_endpoint
}

output "redis_port" {
  description = "Redis 캐시 포트"
  value       = module.environment.redis_port
}

# =============================================
# 보안 그룹 출력값
# =============================================

output "cluster_sg_id" {
  description = "K8s 노드 보안 그룹 ID"
  value       = module.environment.cluster_sg_id
}

output "database_sg_id" {
  description = "데이터베이스 보안 그룹 ID"
  value       = module.environment.database_sg_id
}

output "bastion_db_sg_id" {
  description = "Bastion-DB 보안 그룹 ID"
  value       = module.environment.bastion_db_sg_id
}

output "bastion_was_sg_id" {
  description = "Bastion-WAS 보안 그룹 ID"
  value       = module.environment.bastion_was_sg_id
}

output "squid_lb_sg_id" {
  description = "Squid 내부 LB 보안 그룹 ID"
  value       = module.environment.squid_lb_sg_id
}

output "user_lb_sg_id" {
  description = "사용자 대면 LB 보안 그룹 ID"
  value       = module.environment.user_lb_sg_id
}

# =============================================
# Bastion 출력값
# =============================================

output "bastion_k8s_mgr_public_ip" {
  description = "K8s 관리용 Bastion Public IP"
  value       = module.environment.bastion_k8s_mgr_public_ip
}

output "bastion_db_public_ip" {
  description = "DB 전용 Bastion Public IP"
  value       = module.environment.bastion_db_public_ip
}

output "resolved_bastion_image_id" {
  description = "최종 적용된 Bastion 이미지 ID"
  value       = local.effective_bastion_image_id
}

output "resolved_ubuntu_image_id" {
  description = "최종 적용된 Squid VM 이미지 ID"
  value       = local.effective_ubuntu_image_id
}
