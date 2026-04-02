<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 -->

# policies/conftest/ — Conftest Terraform 정책

## Purpose

Conftest Rego 정책으로 OpenTofu/Terraform plan JSON을 검증합니다.
CI/CD 파이프라인에서 IaC 변경 시 리전, 태그, 보안 설정을 강제합니다.
OPA와 달리 Terraform JSON 스키마에 맞춘 패턴 매칭을 사용합니다.

## Key Files

| 파일 | 대상 | 설명 |
|------|------|------|
| `terraform/region.rego` | Terraform Resource | 허용 리전(kr-west1, kr-east1) 검증 |
| `terraform/tags.rego` | Terraform Resource | 필수 태그(environment, team, managed-by) 검증 |
| `terraform/security.rego` | Terraform Resource | 보안 설정(encryption, lifecycle) 검증 |
| Implicit | modules/ | root module에서 모듈 호출 검증 |

## Plan JSON Structure

Conftest는 `tofu plan -json` 출력을 대상으로 합니다:

```json
{
  "resource_changes": [
    {
      "type": "aws_vpc",
      "name": "main",
      "change": {
        "after": {
          "cidr_block": "10.0.0.0/16",
          "tags": {
            "Name": "scp-vpc",
            "environment": "dev",
            "team": "platform"
          }
        }
      }
    }
  ]
}
```

## For AI Agents

### Working In This Directory

**Conftest 정책 작성 패턴:**

```rego
package main

import future.keywords.contains

# VPC 리소스 검증
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_vpc"
    
    after := resource.change.after
    region := after.scp_region
    not contains(["kr-west1", "kr-east1"], region)
    
    msg := sprintf(
        "[SCP-TF-REGION-001] VPC '%s': 허용되지 않는 리전 '%s'",
        [resource.name, region]
    )
}
```

**리소스별 검증 패턴:**

```rego
# 특정 리소스 타입만 검증
resource.type in ["aws_instance", "aws_db_instance"]

# 리소스 속성 접근
after := resource.change.after
after.tags.environment  # 태그 접근
after.scp_region        # 커스텀 속성

# 배열/객체 반복
some i, tag in after.tags
tag == "prod"
```

### Testing Requirements

**로컬 Conftest 검증:**

```bash
# Conftest 설치
brew install conftest

# tofu plan JSON 생성 및 검증
cd environments
tofu init -backend=false
tofu plan -json > plan.json

# 정책 검증
conftest test -p ../policies/conftest/terraform/ plan.json -v

# 특정 정책만 검증
conftest test -p ../policies/conftest/terraform/region.rego plan.json
```

**정책 테스트 체크리스트:**

- [ ] 허용되는 리전(kr-west1, kr-east1)으로 테스트
- [ ] 거부되는 리전(us-east-1, ap-northeast-1)으로 테스트
- [ ] 필수 태그 누락 시 거부 테스트
- [ ] encryption, lifecycle 설정 검증
- [ ] 여러 환경(dev, staging, prod) tfvars로 테스트

### Common Patterns

**1. 리전 검증 (region.rego)**

```rego
deny[msg] {
    resource := input.resource_changes[_]
    # 리전을 설정하는 모든 리소스 검증
    resource.type in [
        "aws_instance",
        "aws_db_instance",
        "aws_s3_bucket",
        "samsungcloudplatformv2_vpc"
    ]
    
    after := resource.change.after
    region := after.region
    
    # 허용 리전 확인
    allowed := ["kr-west1", "kr-east1"]
    not region in allowed
    
    msg := sprintf(
        "[SCP-TF-REGION] %s '%s': 리전 '%s' 미허용",
        [resource.type, resource.name, region]
    )
}
```

**2. 필수 태그 검증 (tags.rego)**

```rego
deny[msg] {
    resource := input.resource_changes[_]
    
    # 태그가 있어야 하는 리소스 타입
    resource.type in [
        "aws_instance",
        "aws_vpc",
        "aws_security_group"
    ]
    
    after := resource.change.after
    tags := after.tags
    
    # 필수 태그 확인
    required := ["environment", "team", "managed-by"]
    missing := [tag | tag := required[_]; not tags[tag]]
    
    count(missing) > 0
    
    msg := sprintf(
        "[SCP-TF-TAGS] %s '%s': 필수 태그 누락 %v",
        [resource.type, resource.name, missing]
    )
}
```

**3. 암호화 검증 (security.rego)**

```rego
deny[msg] {
    resource := input.resource_changes[_]
    
    # 암호화가 필수인 리소스
    resource.type in ["aws_ebs_volume", "aws_rds_cluster"]
    
    after := resource.change.after
    
    # S3 백엔드라면 encrypt = true 필수
    resource.type == "aws_s3_bucket"
    not after.server_side_encryption_configuration
    
    msg := sprintf(
        "[SCP-TF-SEC] %s '%s': 암호화 미설정",
        [resource.type, resource.name]
    )
}
```

**4. prod 환경 protect (lifecycle.rego)**

```rego
deny[msg] {
    resource := input.resource_changes[_]
    
    # prod critical 리소스
    after := resource.change.after
    after.tags.environment == "prod"
    
    critical_types := [
        "aws_db_instance",
        "aws_rds_cluster",
        "samsungcloudplatformv2_ske_cluster"
    ]
    
    resource.type in critical_types
    
    # prevent_destroy 확인
    not after.lifecycle.prevent_destroy
    
    msg := sprintf(
        "[SCP-TF-PROTECT] %s '%s': prod 환경 prevent_destroy 필수",
        [resource.type, resource.name]
    )
}
```

## CI/CD Integration

**policy-check.yaml 워크플로우:**

```yaml
jobs:
  conftest-terraform:
    name: Conftest Terraform 검증
    runs-on: ubuntu-latest
    steps:
      - name: tofu plan JSON 생성
        run: |
          cd environments
          tofu init -backend=false
          tofu plan -json -var-file=dev.tfvars > plan.json
      
      - name: Conftest 정책 검증
        run: |
          conftest test \
            -p policies/conftest/terraform/ \
            environments/plan.json \
            -v
```

## Dependencies

| 의존성 | 역할 |
|--------|------|
| Conftest CLI | Terraform plan JSON 검증 엔진 |
| OpenTofu / Terraform | plan JSON 생성 |
| OPA (Rego 엔진) | Conftest 기반 정책 실행 |

## 정책 추가 시 체크리스트

- [ ] 정책 ID: `[SCP-TF-{DOMAIN}]` 형식 (REGION/TAGS/SEC/PROTECT 등)
- [ ] 메시지: 한국어 + 리소스 타입 + 세부 사항
- [ ] `resource.type` 명시적으로 대상 지정
- [ ] `resource.change.after` 속성 접근 검증
- [ ] `tofu plan -json` 으로 로컬 테스트
- [ ] prod 환경 특수 규칙은 별도 섹션 작성
- [ ] 모든 SCP 리소스 타입(`samsungcloudplatformv2_*`) 포함
