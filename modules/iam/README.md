# IAM 모듈

SCP IAM 역할(Role), 정책(Policy), 그룹(Group)을 생성하고 연결합니다.
Terraform 상태 백엔드 접근 권한, SKE 노드 프로파일, 운영자 권한 그룹 등을 관리합니다.

---

## 생성 리소스

| SCP 리소스 | 설명 |
|-----------|------|
| `samsungcloudplatformv2_iam_role` | IAM 역할 |
| `samsungcloudplatformv2_iam_policy` | IAM 정책 |
| `samsungcloudplatformv2_iam_role_policy_attachment` | 역할-정책 연결 |
| `samsungcloudplatformv2_iam_group` | IAM 그룹 |
| `samsungcloudplatformv2_iam_group_membership` | 그룹 멤버십 (조건부) |

---

## 입력 변수

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `role_name` | `string` | — | 필수 | IAM 역할 이름 |
| `role_description` | `string` | — | 필수 | IAM 역할 설명 |
| `trust_policy` | `string` | — | 필수 | 역할 수임 주체 정의 (JSON) |
| `policy_name` | `string` | — | 필수 | IAM 정책 이름 |
| `policy_document` | `string` | — | 필수 | IAM 정책 문서 (JSON) |
| `group_name` | `string` | — | 필수 | IAM 그룹 이름 |
| `group_members` | `list(string)` | `[]` | 선택 | 그룹에 추가할 사용자 ID 목록 |
| `environment` | `string` | — | 필수 | 배포 환경 (`dev`, `staging`, `prod`) |
| `tags` | `map(string)` | `{}` | 선택 | 공통 태그 |

---

## 출력 값

| 출력명 | 타입 | 설명 |
|--------|------|------|
| `role_id` | `string` | 생성된 IAM 역할 ID |
| `role_arn` | `string` | IAM 역할 ARN |
| `policy_id` | `string` | 생성된 IAM 정책 ID |
| `group_id` | `string` | 생성된 IAM 그룹 ID |

---

## 사용 예시

### Terraform 상태 백엔드 접근 역할

```hcl
module "iam_tfstate" {
  source = "../modules/iam"

  environment      = "dev"
  role_name        = "dev-tfstate-role"
  role_description = "dev 환경 Terraform 상태 파일 접근 역할"

  trust_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "service.example.internal" }
      Action    = "sts:AssumeRole"
    }]
  })

  policy_name = "dev-tfstate-policy"
  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:scp:s3:::dev-tfstate-*",
          "arn:scp:s3:::dev-tfstate-*/*"
        ]
      }
    ]
  })

  group_name   = "dev-platform-group"
  group_members = []

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }
}
```

### SKE 노드 IAM 프로파일

```hcl
module "iam_ske_node" {
  source = "../modules/iam"

  environment      = "prod"
  role_name        = "prod-ske-node-role"
  role_description = "prod SKE 노드 IAM 역할"

  trust_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "service.example.internal" }
      Action    = "sts:AssumeRole"
    }]
  })

  policy_name = "prod-ske-node-policy"
  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken", "ecr:BatchGetImage"]
        Resource = "*"
      }
    ]
  })

  group_name    = "prod-ske-group"
  group_members = []

  tags = {
    environment = "prod"
    team        = "platform"
    managed-by  = "terraform"
  }
}
```

---

## 주의사항 및 제약사항

- **최소 권한 원칙**: `policy_document`는 필요한 최소한의 권한만 부여하세요. `"Action": "*"` 또는 `"Resource": "*"` 조합은 사용하지 마세요.
- **group_members**: 빈 리스트인 경우 `iam_group_membership` 리소스가 생성되지 않습니다. 사용자 추가는 SCP 콘솔 또는 별도 모듈 인스턴스로 관리할 수 있습니다.
- **trust_policy**: SCP IAM의 Principal 형식은 AWS IAM과 다를 수 있습니다. SCP Provider 문서를 확인하세요.
- **역할-정책 연결**: 이 모듈은 하나의 역할에 하나의 정책만 연결합니다. 복수의 정책이 필요한 경우 모듈을 여러 번 호출하거나 정책을 병합하세요.
