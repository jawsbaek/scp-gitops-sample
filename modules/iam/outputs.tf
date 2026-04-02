# IAM 모듈 출력값
# 다른 모듈에서 참조할 수 있는 IAM 리소스의 핵심 정보를 출력합니다.

output "role_id" {
  description = "생성된 IAM 역할의 ID"
  value       = samsungcloudplatformv2_iam_role.main.id
}

output "role_arn" {
  description = "생성된 IAM 역할의 ARN"
  value       = samsungcloudplatformv2_iam_role.main.arn
}

output "role_name" {
  description = "IAM 역할 이름"
  value       = samsungcloudplatformv2_iam_role.main.name
}

output "policy_id" {
  description = "생성된 IAM 정책의 ID"
  value       = samsungcloudplatformv2_iam_policy.main.id
}

output "policy_name" {
  description = "IAM 정책 이름"
  value       = samsungcloudplatformv2_iam_policy.main.name
}

output "group_id" {
  description = "생성된 IAM 그룹의 ID"
  value       = samsungcloudplatformv2_iam_group.main.id
}

output "group_name" {
  description = "IAM 그룹 이름"
  value       = samsungcloudplatformv2_iam_group.main.name
}
