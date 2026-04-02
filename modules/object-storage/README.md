# Object Storage 모듈

SCP Object Storage(S3 호환) 버킷을 생성합니다.
서버 사이드 암호화(AES256), 버저닝, 라이프사이클 정책을 지원합니다.
Terraform 상태 파일 백엔드, 애플리케이션 데이터, 로그/백업 저장소로 활용됩니다.

---

## 생성 리소스

| SCP 리소스 | 설명 |
|-----------|------|
| `samsungcloudplatformv2_object_storage_bucket` | Object Storage 버킷 |

---

## 입력 변수

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `bucket_name` | `string` | — | 필수 | 버킷 이름 (SCP 내 전역 고유) |
| `region` | `string` | `"kr-west1"` | 선택 | 버킷 생성 리전 (`kr-west1` 또는 `kr-east1`만 허용) |
| `account_id` | `string` | — | 필수 | SCP 프로젝트 ID |
| `environment` | `string` | — | 필수 | 배포 환경 (`dev`, `staging`, `prod`) |
| `enable_versioning` | `bool` | `true` | 선택 | 버저닝 활성화 여부 |
| `enable_encryption` | `bool` | `true` | 선택 | AES256 서버 사이드 암호화 활성화 여부 |
| `lifecycle_rules` | `list(object)` | `[]` | 선택 | 라이프사이클 규칙 목록 |
| `tags` | `map(string)` | `{}` | 선택 | 공통 태그 |

### lifecycle_rules 객체 스키마

```hcl
object({
  prefix          = string  # 적용할 객체 키 접두사 (예: "logs/", "" = 전체)
  expiration_days = number  # 객체 자동 삭제 일수
})
```

---

## 출력 값

| 출력명 | 타입 | 설명 |
|--------|------|------|
| `bucket_id` | `string` | 버킷 ID |
| `bucket_name` | `string` | 버킷 이름 |
| `bucket_endpoint` | `string` | S3 호환 API 엔드포인트 URL |
| `versioning_enabled` | `bool` | 버저닝 활성화 여부 |
| `encryption_enabled` | `bool` | 암호화 활성화 여부 |

---

## 사용 예시

### Terraform 상태 파일 백엔드용 버킷

```hcl
module "tfstate_bucket" {
  source = "../modules/object-storage"

  bucket_name = "dev-tfstate-bucket"
  region      = "kr-west1"
  account_id  = var.account_id
  environment = "dev"

  enable_versioning = true   # 상태 파일 버전 관리 필수
  enable_encryption = true   # 상태 파일 암호화 필수 (CLAUDE.md 보안 요구사항)

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }
}
```

### 로그 버킷 (라이프사이클 포함)

```hcl
module "log_bucket" {
  source = "../modules/object-storage"

  bucket_name = "dev-app-logs-bucket"
  region      = "kr-west1"
  account_id  = var.account_id
  environment = "dev"

  enable_versioning = false  # 로그는 버저닝 불필요
  enable_encryption = true

  lifecycle_rules = [
    {
      prefix          = "access-logs/"
      expiration_days = 90   # 접근 로그 90일 후 자동 삭제
    },
    {
      prefix          = "error-logs/"
      expiration_days = 365  # 에러 로그 1년 보존
    }
  ]

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }
}
```

### S3 호환 API로 접근

```bash
# AWS CLI (SCP Object Storage는 S3 호환)
aws s3 ls s3://dev-tfstate-bucket/ \
  --endpoint-url <bucket_endpoint> \
  --aws-access-key-id $SCP_TF_ACCESS_KEY \
  --aws-secret-access-key $SCP_TF_SECRET_KEY

# Terraform 백엔드 설정 예시 (environments/backend.tf)
terraform {
  backend "s3" {
    bucket   = "dev-tfstate-bucket"
    key      = "terraform.tfstate"
    region   = "kr-west1"
    endpoint = "https://object-store.kr-west1.example-cloud.com"
    skip_credentials_validation = true
    encrypt  = true

    access_key = # SCP_TF_ACCESS_KEY 환경변수로 주입
    secret_key = # SCP_TF_SECRET_KEY 환경변수로 주입
  }
}
```

---

## 주의사항 및 제약사항

- **암호화 필수**: 상태 파일 및 민감 데이터를 저장하는 버킷은 반드시 `enable_encryption = true`로 설정해야 합니다 (CLAUDE.md 보안 요구사항).
- **허용 리전**: `kr-west1`, `kr-east1`만 허용됩니다. validation 블록으로 강제됩니다.
- **버킷 이름 고유성**: 버킷 이름은 SCP 프로젝트 내에서 전역 고유해야 합니다. 환경명을 접두사로 포함하는 것을 권장합니다 (예: `dev-tfstate-YYYYMM`).
- **버저닝과 라이프사이클**: 버저닝 활성화 시 이전 버전 객체도 라이프사이클 규칙 적용 대상이 됩니다. 비용 관리를 위해 라이프사이클 규칙을 함께 설정하세요.
