<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# environments/ — SCP 인프라 환경 설정

OpenTofu를 사용하여 dev, staging, prod 환경의 SCP 인프라를 IaC 기반으로 관리합니다.
각 환경은 동일한 Terraform 코드를 공유하며, 환경별 설정값은 `{env}.tfvars`로 주입됩니다.

## Purpose

- **환경 분리**: dev(비용 최소화), staging(프로덕션 검증), prod(고가용성 + 삭제 방지)
- **IaC 관리**: 모든 인프라를 코드로 선언적으로 관리
- **상태 추적**: SCP Object Storage(S3 호환)에 암호화된 상태 파일 저장

## Key Files

| 파일 | 설명 |
|------|------|
| `backend.tf` | SCP Object Storage 백엔드 공통 설정 (암호화, 경로 스타일) |
| `providers.tf` | SCP Provider v2 (samsungcloudplatformv2 v3.1.7) 설정 |
| `main.tf` | modules/environment 호출 진입점 (이미지 탐지, prod 가드 포함) |
| `variables.tf` | 환경 공유 변수 (리전 검증, K8s 버전 등) |
| `data.tf` | 동적 리소스 조회 (Ubuntu 이미지, 엔진 버전, SKE K8s 버전) |
| `outputs.tf` | 배포 후 참조값 (VPC ID, 클러스터 엔드포인트, DB 접속정보) |
| `dev.tfvars` | 개발 환경 설정 (단일 AZ, HA 비활성, 최소 비용) |
| `staging.tfvars` | 스테이징 환경 설정 (멀티 AZ, prod 검증) |
| `prod.tfvars` | 프로덕션 환경 설정 (HA 활성, 삭제 방지, 엄격한 보안) |
| `dev/`, `staging/`, `prod/` | 환경별 terraform.tfvars 및 향후 멀티-워크스페이스 예약 공간 |

## For AI Agents

### Working In This Directory

#### 주요 작업

1. **환경별 배포**
   ```bash
   /usr/bin/make init ENV=dev
   /usr/bin/make plan ENV=dev
   /usr/bin/make conftest-check ENV=dev
   /usr/bin/make apply ENV=dev
   /usr/bin/make output ENV=dev
   ```
   - `make` 대신 반드시 `/usr/bin/make` 사용 (zsh autoload 충돌 방지)
   - `parallelism=3` 자동 적용 (SCP API 레이트 리밋)

2. **변수 설정 확인**
   - 환경변수: `SCP_TF_ACCESS_KEY`, `SCP_TF_SECRET_KEY`, `TF_VAR_db_admin_password`
   - `~/.claude/settings.json` env 섹션 또는 CI 시크릿으로 주입

3. **상태 파일 관리**
   - 위치: SCP Object Storage (S3 호환)
   - 버킷: `scp-gitops-tfstate-{env}`
   - 암호화: AES256, `encrypt = true` 필수

### Common Patterns

#### 환경별 설정 패턴

```hcl
# variables.tf에 환경 검증 포함
variable "region" {
  validation {
    condition     = contains(["kr-west1", "kr-east1"], var.region)
    error_message = "허용 리전: kr-west1, kr-east1 만"
  }
}

# main.tf에서 modules/environment 호출
module "environment" {
  source = "../modules/environment"
  
  # tfvars에서 주입받은 값 전달
  environment              = var.environment
  region                   = var.region
  vpc_cidr                 = var.vpc_cidr
  k8s_version              = var.k8s_version
  
  # prod 환경에서만 삭제 방지
  enable_deletion_protection = var.environment == "prod" ? true : false
}
```

#### 이미지 탐지 및 폴백

```hcl
# data.tf에서 Ubuntu 이미지 동적 조회
data "samsungcloudplatformv2_images" "ubuntu" {
  name_pattern = "ubuntu-24.04*"
  status       = "ACTIVE"
}

# 미탐지 시 고정 이미지 ID로 폴백
locals {
  ubuntu_image_id = try(
    data.samsungcloudplatformv2_images.ubuntu.images[0].id,
    "img-<fallback-id>"
  )
}
```

#### prod 환경 보호

- `enable_deletion_protection = true` 설정
- VPC, SKE 클러스터, DB에 `lifecycle { prevent_destroy = true }` 적용
- 모든 삭제 작업 전에 팀 전체 검토 필수

## Dependencies

| 모듈 | 경로 | 용도 |
|------|------|------|
| environment | `../modules/environment/` | 환경별 통합 모듈 (VPC, SKE, DB, SG 등) |
| vpc | `../modules/vpc/` | VPC 네트워크 (서브넷, IGW, NAT GW) |
| ske-cluster | `../modules/ske-cluster/` | SKE 클러스터 + 노드풀 |
| security | `../modules/security/` | Security Group + 방화벽 규칙 |
| database | `../modules/database/` | EPAS / Redis (선택) |
| bastion | `../modules/bastion/` | 배스천 VM |
| load-balancer | `../modules/load-balancer/` | 로드 밸런서 |

### 정책 검증

- **Conftest**: `policies/conftest/terraform/` — tofu plan JSON 검증
- **OPA**: `policies/opa/*.rego` — K8s 런타임 정책
- **Kyverno**: `policies/kyverno/*.yaml` — K8s 어드미션 컨트롤

### 외부 의존성

- **OpenTofu**: >= 1.8.8 (Terraform 대신 tofu 권장)
- **SCP Provider v2**: samsungcloudplatformv2 v3.1.7
- **AWS CLI**: S3 상태 파일 접근 (선택)

### 환경 특성 요약

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| VPC CIDR | 10.10.0.0/16 | 10.20.0.0/16 | 10.30.0.0/16 |
| 가용 영역 | 단일 (kr-west1a) | 멀티 (kr-west1a, kr-west1b) | 멀티 (kr-west1a, kr-west1b) |
| DB HA | false | true | true |
| 삭제 방지 | false | false | true |
| Argo CD 동기화 | 자동 | 자동 | 수동 승인 |
| 배포 태그 | main | v*.*.*-rc.* | v*.*.* |

---

**참고**: 세부 내용은 [environments/README.md](./README.md) 참조
