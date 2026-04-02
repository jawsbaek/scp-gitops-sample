# Object Storage 모듈 출력값
# 다른 모듈에서 참조할 수 있는 버킷 리소스의 핵심 정보를 출력합니다.

output "bucket_id" {
  description = "생성된 Object Storage 버킷의 ID"
  value       = samsungcloudplatformv2_object_storage_bucket.main.id
}

output "bucket_name" {
  description = "생성된 Object Storage 버킷의 이름"
  value       = samsungcloudplatformv2_object_storage_bucket.main.bucket_name
}

output "bucket_endpoint" {
  description = "Object Storage 버킷 엔드포인트 (S3 호환 API URL)"
  value       = samsungcloudplatformv2_object_storage_bucket.main.endpoint
}

output "versioning_enabled" {
  description = "버저닝 활성화 여부"
  value       = var.enable_versioning
}

output "encryption_enabled" {
  description = "서버 사이드 암호화 활성화 여부"
  value       = var.enable_encryption
}
