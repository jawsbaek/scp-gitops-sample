# Terraform Plan 정책 검증
# Conftest를 사용하여 terraform plan JSON 출력에 대한 정책을 검증합니다.
package terraform

import future.keywords.in
import future.keywords.if

# ============================================================
# 정책 메타데이터
# ============================================================
# 정책명: scp-terraform-plan-policy
# 버전: v1.0.0
# 목적: Terraform plan 결과에 대한 보안/규정 준수 검증

# ============================================================
# 허용된 SCP 리전
# ============================================================
allowed_regions := {"KR-1", "KR-2"}

# 필수 태그 목록
required_tags := {"environment", "managed-by"}

# ============================================================
# 위반 감지 규칙
# ============================================================

# 규칙 1: 미허용 리전 사용 차단
deny[msg] {
    resource := input.resource_changes[_]
    resource.change.actions[_] in {"create", "update"}

    region := resource.change.after.region
    region != null
    not region in allowed_regions

    msg := sprintf(
        "[SCP-TF-001] 미허용 리전 사용: 리소스 '%s'가 '%s' 리전을 사용합니다. 허용 리전: %v",
        [resource.address, region, allowed_regions]
    )
}

# 규칙 2: 필수 태그 누락 검사
warn[msg] {
    resource := input.resource_changes[_]
    resource.change.actions[_] in {"create", "update"}

    tags := object.get(resource.change.after, "tags", {})
    tags != null

    some required_tag in required_tags
    not tags[required_tag]

    msg := sprintf(
        "[SCP-TF-002] 필수 태그 누락: 리소스 '%s'에 '%s' 태그가 없습니다.",
        [resource.address, required_tag]
    )
}

# 규칙 3: 삭제 작업 경고
warn[msg] {
    resource := input.resource_changes[_]
    resource.change.actions[_] == "delete"

    msg := sprintf(
        "[SCP-TF-003] 리소스 삭제 예정: '%s' (%s)가 삭제됩니다. 의도된 변경인지 확인하세요.",
        [resource.address, resource.type]
    )
}
