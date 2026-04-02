<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# keypair/

## Purpose

VM(Bastion, Squid 등) SSH 접근용 키페어를 생성합니다.
간단한 모듈로 키페어 이름만 받아 SCP에서 관리형 키페어를 생성합니다.

## Key Files

| File | Description |
|------|-------------|
| `main.tf` | keypair 리소스 정의 (samsungcloudplatformv2_virtualserver_keypair) |
| `variables.tf` | name, environment, tags 변수 |
| `outputs.tf` | keypair ID, name 출력 |

## Subdirectories

N/A

## For AI Agents

### Working In This Directory

- **키페어**: SCP 관리형 키페어 자동 생성
- **프라이빗 키 다운로드**: SCP 콘솔 또는 API에서 프라이빗 키를 다운로드하여 ~/.ssh/에 저장
- **권한 설정**: `chmod 600 ~/.ssh/<keypair-name>.pem`로 권한 제한
- **재사용**: 환경별 키페어 또는 공유 키페어 선택 가능

### Common Patterns

```hcl
# 키페어 생성
module "keypair" {
  source      = "../keypair"
  name        = "${var.environment}-bastion-key"
  environment = var.environment
  tags        = var.tags
}

# 환경별 키페어 (dev.tfvars)
keypair_name = "dev-bastion-key"

# Bastion VM에서 사용
variable "keypair_name" {
  description = "VM SSH 접근용 키페어 이름"
  type        = string
}
```

## Dependencies

### Internal
- 자체 모듈 (다른 모듈에 의존하지 않음)

### External
- **Provider**: `samsungcloudplatformv2` v3.1.7

## Security Notes

- **프라이빗 키 보관**: 절대 Git에 커밋하지 말 것. `.gitignore`에 `*.pem` 추가
- **권한**: 프라이빗 키 권한 `600`으로 설정 (소유자만 읽기/쓰기)
- **키 로테이션**: 정기적으로 키 재생성 및 이전 키 삭제
- **다중 키**: 팀 규모가 크면 환경별 또는 담당자별 별도 키페어 권장
- **시크릿 관리**: 프라이빗 키는 OpenBao/Vault 같은 시크릿 관리 도구에 저장

## 프라이빗 키 다운로드 방법

1. SCP 콘솔에서 키페어 생성 후 프라이빗 키 다운로드
2. 로컬 ~/.ssh/에 저장: `mv <keypair-name>.pem ~/.ssh/`
3. 권한 설정: `chmod 600 ~/.ssh/<keypair-name>.pem`
4. SSH 접근: `ssh -i ~/.ssh/<keypair-name>.pem ubuntu@<bastion-public-ip>`
