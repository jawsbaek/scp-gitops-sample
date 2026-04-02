# 환경 공유 모듈 출력값
# 각 환경의 outputs.tf에서 module.environment.* 으로 참조합니다.

# =============================================
# VPC 출력값
# =============================================

output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "vpc_cidr" {
  description = "VPC CIDR"
  value       = module.vpc.vpc_cidr
}

output "public_subnet_ids" {
  description = "퍼블릭 서브넷 ID 목록"
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "프라이빗 서브넷 ID 목록"
  value       = module.vpc.private_subnet_ids
}

output "nat_gateway_id" {
  description = "NAT Gateway ID"
  value       = module.vpc.nat_gateway_id
}

# =============================================
# SKE 클러스터 출력값
# =============================================

output "cluster_id" {
  description = "SKE 클러스터 ID"
  value       = module.ske_cluster.cluster_id
}

output "cluster_name" {
  description = "SKE 클러스터 이름"
  value       = module.ske_cluster.cluster_name
}

output "k8s_version" {
  description = "배포된 Kubernetes 버전"
  value       = module.ske_cluster.k8s_version
}

# =============================================
# 데이터베이스 출력값
# =============================================

output "epas_id" {
  description = "EPAS 인스턴스 ID (enable_epas=false이면 null)"
  value       = var.enable_epas ? module.database_epas[0].db_id : null
}

output "epas_endpoint" {
  description = "EPAS 데이터베이스 엔드포인트 (enable_epas=false이면 null)"
  value       = var.enable_epas ? module.database_epas[0].db_endpoint : null
}

output "epas_port" {
  description = "EPAS 데이터베이스 포트 (enable_epas=false이면 null)"
  value       = var.enable_epas ? module.database_epas[0].db_port : null
}

output "redis_id" {
  description = "Redis 인스턴스 ID (enable_redis=false이면 null)"
  value       = var.enable_redis ? module.database_redis[0].db_id : null
}

output "redis_endpoint" {
  description = "Redis 캐시 엔드포인트 (enable_redis=false이면 null)"
  value       = var.enable_redis ? module.database_redis[0].db_endpoint : null
}

output "redis_port" {
  description = "Redis 캐시 포트 (enable_redis=false이면 null)"
  value       = var.enable_redis ? module.database_redis[0].db_port : null
}

# =============================================
# 보안 그룹 출력값
# =============================================

output "cluster_sg_id" {
  description = "K8s 노드 보안 그룹 ID"
  value       = module.sg_k8s_nodes.security_group_id
}

output "database_sg_id" {
  description = "데이터베이스 보안 그룹 ID"
  value       = module.sg_db.security_group_id
}

output "bastion_db_sg_id" {
  description = "Bastion-DB 보안 그룹 ID"
  value       = module.sg_bastion_db.security_group_id
}

output "bastion_was_sg_id" {
  description = "Bastion-WAS 보안 그룹 ID"
  value       = module.sg_bastion_was.security_group_id
}

output "squid_lb_sg_id" {
  description = "Squid 내부 LB 보안 그룹 ID"
  value       = module.sg_squid_lb.security_group_id
}

output "user_lb_sg_id" {
  description = "사용자 대면 LB 보안 그룹 ID"
  value       = module.sg_user_lb.security_group_id
}

# =============================================
# Bastion 출력값
# =============================================

output "bastion_k8s_mgr_id" {
  description = "K8s 관리용 Bastion VM ID"
  value       = module.bastion_k8s_mgr.bastion_id
}

output "bastion_k8s_mgr_public_ip" {
  description = "K8s 관리용 Bastion Public IP"
  value       = module.bastion_k8s_mgr.bastion_public_ip
}

output "bastion_db_id" {
  description = "DB 전용 Bastion VM ID"
  value       = module.bastion_db.bastion_id
}

output "bastion_db_public_ip" {
  description = "DB 전용 Bastion Public IP"
  value       = module.bastion_db.bastion_public_ip
}

# =============================================
# 로드 밸런서 출력값
# =============================================

output "squid_lb_id" {
  description = "Squid LB ID"
  value       = var.squid_enabled && var.proxy_subnet_name != "" ? module.load_balancer_squid[0].lb_id : null
}

output "user_lb_id" {
  description = "User LB ID (enable_user_lb=false 시 null)"
  value       = var.enable_user_lb ? module.load_balancer_user[0].lb_id : null
}

# =============================================
# 키페어 출력값 (최초 생성 시에만 유효)
# =============================================

output "bastion_keypair_name" {
  description = "Bastion 키페어 이름"
  value       = module.keypair_bastion.name
}

output "bastion_private_key" {
  description = "Bastion SSH 개인키 PEM (최초 생성 시에만 제공)"
  value       = module.keypair_bastion.private_key
  sensitive   = true
}

output "squid_keypair_name" {
  description = "Squid Proxy 키페어 이름"
  value       = var.squid_enabled ? module.keypair_squid[0].name : null
}

output "squid_private_key" {
  description = "Squid SSH 개인키 PEM (최초 생성 시에만 제공)"
  value       = var.squid_enabled ? module.keypair_squid[0].private_key : null
  sensitive   = true
}
