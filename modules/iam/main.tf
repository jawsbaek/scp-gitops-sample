# IAM 모듈 - Samsung Cloud Platform (SCP) IAM 리소스
# IAM 역할, 정책, 그룹을 생성하고 연결합니다.

terraform {
  required_version = ">= 1.11.0"
  required_providers {
    samsungcloudplatformv2 = {
      source = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
    }
  }
}

# =============================================
# IAM 역할 생성
# trust_policy를 통해 어떤 주체가 이 역할을 수임할 수 있는지 정의합니다.
# =============================================
resource "samsungcloudplatformv2_iam_role" "main" {
  name         = var.role_name
  description  = var.role_description
  trust_policy = var.trust_policy

  tags = merge(var.tags, {
    Name        = var.role_name
    environment = var.environment
    managed-by  = "terraform"
  })
}

# =============================================
# IAM 정책 생성
# JSON 형식의 정책 문서로 허용/거부할 액션을 정의합니다.
# =============================================
resource "samsungcloudplatformv2_iam_policy" "main" {
  name        = var.policy_name
  description = "${var.environment} 환경 IAM 정책 - ${var.policy_name}"
  policy      = var.policy_document

  tags = merge(var.tags, {
    Name        = var.policy_name
    environment = var.environment
    managed-by  = "terraform"
  })
}

# =============================================
# IAM 역할-정책 연결
# 생성된 역할에 정책을 부여합니다.
# =============================================
resource "samsungcloudplatformv2_iam_role_policy_attachment" "main" {
  role_id   = samsungcloudplatformv2_iam_role.main.id
  policy_id = samsungcloudplatformv2_iam_policy.main.id

  depends_on = [
    samsungcloudplatformv2_iam_role.main,
    samsungcloudplatformv2_iam_policy.main,
  ]
}

# =============================================
# IAM 그룹 생성
# 사용자를 그룹으로 묶어 권한을 일괄 관리합니다.
# =============================================
resource "samsungcloudplatformv2_iam_group" "main" {
  name        = var.group_name
  description = "${var.environment} 환경 IAM 그룹 - ${var.group_name}"

  tags = merge(var.tags, {
    Name        = var.group_name
    environment = var.environment
    managed-by  = "terraform"
  })
}

# =============================================
# IAM 그룹 멤버십
# 그룹에 사용자를 추가합니다. group_members가 비어있으면 생략합니다.
# =============================================
resource "samsungcloudplatformv2_iam_group_membership" "main" {
  count = length(var.group_members) > 0 ? 1 : 0

  group_id = samsungcloudplatformv2_iam_group.main.id
  members  = var.group_members

  depends_on = [samsungcloudplatformv2_iam_group.main]
}
