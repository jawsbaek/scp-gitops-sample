<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# object-storage/

## Purpose

SCP Object Storage(S3 호환) 버킷을 생성합니다.
서버 사이드 암호화, 버저닝, 라이프사이클 정책, 접근 제어를 관리하며,
Terraform 상태 파일 백엔드로도 사용됩니다.

## Key Files

| File | Description |
|------|-------------|
| `main.tf` | 버킷 생성, 암호화, 버저닝, 라이프사이클, ACL, CORS 정책 정의 |
| `variables.tf` | bucket_name, region, encryption, versioning, lifecycle 정책 등 |
| `outputs.tf` | 버킷 이름, 엔드포인트, region 출력 |

## Subdirectories

N/A

## For AI Agents

### Working In This Directory

- **버킷 생성**: `samsungcloudplatformv2_object_storage_bucket`
- **암호화**: AES256 서버 사이드 암호화 기본 지원
- **버저닝**: 이전 버전 유지로 실수 삭제/덮어쓰기 복구
- **라이프사이클**: 오래된 버전/객체 자동 삭제 정책
- **ACL**: 버킷 수준 접근 제어 (Private, Public-Read 등)

### Common Patterns

```hcl
# 버킷 생성 (기본 설정)
resource "samsungcloudplatformv2_object_storage_bucket" "main" {
  bucket_name = "my-app-bucket"
  region      = "kr-west1"
  
  # 암호화
  server_side_encryption {
    algorithm = "AES256"
  }
  
  # 버저닝
  versioning {
    enabled = true
  }
}

# 라이프사이클 정책 (구 버전 자동 삭제)
lifecycle_rule {
  enabled = true
  
  noncurrent_version_expiration {
    days = 30  # 30일 이후 구 버전 삭제
  }
}
```

## Dependencies

### Internal
- 자체 모듈 (다른 모듈에 의존하지 않음)

### External
- **Provider**: `samsungcloudplatformv2` v3.1.7
- **리전**: `kr-west1`, `kr-east1` 만 허용

## 주요 용도

| 용도 | 설정 |
|-----|------|
| Terraform 상태 백엔드 | 버저닝 활성화, 암호화 필수, 접근 제어 Private |
| 애플리케이션 데이터 | CORS 정책, 라이프사이클 관리 |
| 로그 저장소 | 라이프사이클 정책으로 구 로그 자동 삭제 |
| 백업 저장소 | 버저닝, 멀티 파트 업로드, 복제 정책 |

## Security Notes

- **암호화**: 전송 중(HTTPS) + 저장 중(AES256) 암호화 필수
- **접근 제어**: 버킷을 Private으로 설정, 필요한 IAM 역할만 접근 허용
- **버전 관리**: 중요 데이터는 버저닝 활성화, 구 버전 삭제 정책 정의
- **공개 접근 차단**: Public-Read ACL 사용 최소화
- **CORS**: 필요한 도메인/메서드만 허용

## Terraform 상태 백엔드로 사용

```hcl
# backend.tf
terraform {
  backend "s3" {
    bucket         = "terraform-state-bucket"
    key            = "dev/terraform.tfstate"
    region         = "kr-west1"
    endpoint       = "https://obs.kr-west1.samsungsdscloud.com"
    encrypt        = true
    sse_algorithm  = "AES256"
  }
}
```
