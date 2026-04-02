<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# iam/

## Purpose

IAM 역할(Role), 정책(Policy), 그룹(Group)을 생성하고 연결합니다.
SCP 리소스에 대한 접근 제어와 권한 위임을 관리하며,
신뢰 정책(trust_policy)으로 역할 수임 대상을 정의합니다.

## Key Files

| File | Description |
|------|-------------|
| `main.tf` | IAM 역할, 정책, 그룹, 역할-정책 연결, 역할-그룹 연결 정의 |
| `variables.tf` | role_name, policy_name, trust_policy (JSON), policy_document (JSON) 등 |
| `outputs.tf` | 역할 ARN, 정책 ARN, 그룹 ARN 출력 |

## Subdirectories

N/A

## For AI Agents

### Working In This Directory

- **역할(Role)**: trust_policy JSON으로 수임 주체(Principal) 정의
- **정책(Policy)**: policy_document JSON으로 허용/거부 액션 정의
- **그룹(Group)**: 사용자/역할 집합을 정책과 함께 관리
- **신뢰 정책**: 특정 서비스(예: SKE, EC2)나 계정이 역할 수임 가능하도록 설정
- **권한 정책**: 어떤 SCP 리소스에 대해 어떤 액션을 허용하는지 명시

### Common Patterns

```hcl
# 신뢰 정책 (SKE 클러스터 서비스 가정)
trust_policy = jsonencode({
  Version = "2012-10-17"
  Statement = [{
    Effect = "Allow"
    Principal = {
      Service = "eks.amazonaws.com"  # SCP SKE 서비스
    }
    Action = "sts:AssumeRole"
  }]
})

# 권한 정책 (특정 리소스에 대한 액션)
policy_document = jsonencode({
  Version = "2012-10-17"
  Statement = [{
    Effect   = "Allow"
    Action   = ["ec2:DescribeInstances", "ec2:TerminateInstances"]
    Resource = "*"
    Condition = {
      StringEquals = {
        "aws:RequestedRegion" = ["kr-west1", "kr-east1"]
      }
    }
  }]
})
```

## Dependencies

### Internal
- 자체 모듈 (다른 모듈에 의존하지 않음)

### External
- **Provider**: `samsungcloudplatformv2` v3.1.7
- **AWS IAM 정책 형식**: SCP는 AWS IAM 정책 형식 호환

## Security Notes

- **최소 권한**: 필요한 액션/리소스만 명시
- **리소스 제약**: 와일드카드 사용 최소화, 특정 리소스 ARN 사용
- **조건부 권한**: StringEquals, IpAddress 등 조건으로 접근 제한
- **신뢰 정책 검증**: 역할 수임 대상 정확성 필수 (타이핑 오류 방지)
- **감사 로깅**: SCP CloudTrail로 IAM 액션 감시

## 주요 액션

| 카테고리 | 액션 예시 |
|---------|----------|
| VPC | `vpc:CreateVpc`, `vpc:DescribeSubnets`, `vpc:DeleteVpc` |
| SKE | `ske:CreateCluster`, `ske:DescribeNodeGroup`, `ske:DeleteCluster` |
| 데이터베이스 | `dbaas:CreateDatabaseInstance`, `dbaas:DescribeDB` |
| 객체 스토리지 | `obs:CreateBucket`, `obs:GetObject`, `obs:PutObject` |
