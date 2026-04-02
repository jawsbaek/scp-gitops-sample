# 보안 모듈 출력값
# 다른 모듈에서 참조할 보안 그룹 정보를 출력합니다.

output "security_group_id" {
  description = "생성된 보안 그룹 ID"
  value       = samsungcloudplatformv2_security_group_security_group.main.id
}

output "security_group_name" {
  description = "생성된 보안 그룹 이름"
  value       = samsungcloudplatformv2_security_group_security_group.main.name
}

output "ingress_rule_ids" {
  description = "생성된 인바운드 보안 그룹 규칙 ID 목록"
  value       = [for r in values(samsungcloudplatformv2_security_group_security_group_rule.ingress) : r.security_group_rule]
}

output "egress_rule_ids" {
  description = "생성된 아웃바운드 보안 그룹 규칙 ID 목록"
  value       = [for r in values(samsungcloudplatformv2_security_group_security_group_rule.egress) : r.security_group_rule]
}
