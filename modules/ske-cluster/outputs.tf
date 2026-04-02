# SKE 클러스터 모듈 출력값
# 다른 모듈 및 환경 설정에서 참조할 클러스터 정보를 출력합니다.

output "cluster_id" {
  description = "SKE 클러스터 ID"
  value       = samsungcloudplatformv2_ske_cluster.main.id
}

output "cluster_name" {
  description = "SKE 클러스터 이름"
  value       = samsungcloudplatformv2_ske_cluster.main.name
}

output "k8s_version" {
  description = "배포된 Kubernetes 버전"
  value       = var.k8s_version
}

output "node_pool_ids" {
  description = "생성된 노드 풀 ID 목록"
  value       = samsungcloudplatformv2_ske_nodepool.main[*].id
}

output "node_pool_names" {
  description = "생성된 노드 풀 이름 목록"
  value       = samsungcloudplatformv2_ske_nodepool.main[*].name
}

output "filestorage_id" {
  description = "SKE 클러스터용 파일스토리지 볼륨 ID"
  value       = samsungcloudplatformv2_filestorage_volume.ske.id
}
