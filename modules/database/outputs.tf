# 데이터베이스 모듈 출력값
# db_type에 따라 해당하는 데이터베이스의 정보를 출력합니다.

# =============================================
# 공통 출력값 (db_type에 따라 조건부 출력)
# =============================================

output "db_id" {
  description = "생성된 데이터베이스 인스턴스 ID"
  value = (
    var.db_type == "epas" ? samsungcloudplatformv2_epas_cluster.main[0].id :
    var.db_type == "redis" ? samsungcloudplatformv2_cachestore_cluster.main[0].id :
    null
  )
}

output "db_endpoint" {
  description = "데이터베이스 접속 엔드포인트 (Virtual IP)"
  value = (
    var.db_type == "epas" ? samsungcloudplatformv2_epas_cluster.main[0].virtual_ip_address :
    var.db_type == "redis" ? null :
    null
  )
}

output "db_port" {
  description = "데이터베이스 접속 포트"
  value       = var.db_port
}

output "db_type" {
  description = "데이터베이스 종류"
  value       = var.db_type
}

output "db_name" {
  description = "데이터베이스 인스턴스 이름"
  value       = var.db_name
}

# =============================================
# EPAS 전용 출력값
# =============================================

output "epas_id" {
  description = "EPAS 인스턴스 ID (EPAS 타입일 때만 유효)"
  value       = length(samsungcloudplatformv2_epas_cluster.main) > 0 ? samsungcloudplatformv2_epas_cluster.main[0].id : null
}

output "epas_virtual_ip" {
  description = "EPAS Virtual IP"
  value       = length(samsungcloudplatformv2_epas_cluster.main) > 0 ? samsungcloudplatformv2_epas_cluster.main[0].virtual_ip_address : null
}

# =============================================
# Redis 전용 출력값
# =============================================

output "redis_id" {
  description = "Redis 인스턴스 ID (Redis 타입일 때만 유효)"
  value       = length(samsungcloudplatformv2_cachestore_cluster.main) > 0 ? samsungcloudplatformv2_cachestore_cluster.main[0].id : null
}
