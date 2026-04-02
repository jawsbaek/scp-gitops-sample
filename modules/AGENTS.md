<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# modules/ — 재사용 Terraform 모듈

Samsung Cloud Platform(SCP) 환경을 구성하는 재사용 가능한 Terraform 모듈들입니다.
각 모듈은 독립적으로 테스트 가능하며, 환경별 루트 모듈(environment/)에서 조합되어 사용됩니다.

## 모듈 목록

| 모듈 | 핵심 리소스 | 참조 |
|------|-------------|------|
| `vpc/` | VPC, 서브넷, IGW, NAT GW (prevent_destroy 적용) | `vpc/AGENTS.md` |
| `security/` | Security Group, 방화벽 규칙 (CIDR 기반 다중 for_each) | `security/AGENTS.md` |
| `ske-cluster/` | SKE 클러스터, 노드풀, 파일스토리지 (prevent_destroy 적용) | `ske-cluster/AGENTS.md` |
| `bastion/` | Bastion Host VM (k8s-mgr, db 타입) | `bastion/AGENTS.md` |
| `database/` | EPAS, Redis DBaaS (HA, 백업 정책) | `database/AGENTS.md` |
| `load-balancer/` | L4/L7 LB, 서버 그룹, 리스너, 헬스 체크 | `load-balancer/AGENTS.md` |
| `object-storage/` | S3 호환 버킷 (암호화, 버저닝, 라이프사이클) | `object-storage/AGENTS.md` |
| `iam/` | IAM 역할, 정책, 그룹, 신뢰 정책 | `iam/AGENTS.md` |
| `keypair/` | SSH 키페어 | `keypair/AGENTS.md` |
| `environment/` | 환경 통합 모듈 (모든 자식 모듈 조합) | `environment/AGENTS.md` |

## 모듈 구조

모든 모듈은 표준 구조를 따릅니다:

```
<module>/
├── main.tf           # 리소스 정의
├── variables.tf      # 입력 변수
├── outputs.tf        # 출력 값
└── AGENTS.md         # 에이전트 가이드 (이 파일)
```

특수 모듈:
- `environment/`: `locals_cidr.tf` 추가 (외부 IP 화이트리스트 관리)

## 핵심 설계 원칙

### 1. SCP Provider v3.1.7 준수
모든 리소스는 `samsungcloudplatformv2` v3.1.7을 사용합니다.

```hcl
terraform {
  required_providers {
    samsungcloudplatformv2 = {
      source  = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
      version = "3.1.7"
    }
  }
}
```

### 2. 서버 타입 형식
반드시 다음 형식을 사용합니다:
- **VM**: `s1v{cpu}m{mem}` (예: `s1v2m4`, `s1v4m8`)
- **DB 표준**: `db1v{cpu}m{mem}` (예: `db1v4m8`)
- **DB 대용량**: `dbh2v{cpu}m{mem}` (예: `dbh2v24m48`)

금지된 형식: `s1.large`, `m5.xlarge` 등

### 3. Validation 블록 필수
모든 변수에 검증 블록을 포함합니다:

```hcl
variable "k8s_version" {
  validation {
    condition     = can(regex("^v\\d+\\.\\d+\\.\\d+$", var.k8s_version))
    error_message = "버전 형식: v1.32.8"
  }
}

variable "vpc_cidr" {
  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "유효한 IPv4 CIDR 형식 (예: 10.0.0.0/16)"
  }
}
```

### 4. Prevent Destroy (prod 환경)
critical 리소스에는 lifecycle을 설정합니다:

```hcl
lifecycle {
  prevent_destroy = true  # prod 환경 필수
}
```

영향받는 리소스:
- VPC (vpc 모듈)
- SKE 클러스터 (ske-cluster 모듈)
- 데이터베이스 (database 모듈)

### 5. 다중 CIDR for_each 패턴
security/bastion/squid-proxy 모듈은 CIDR 배열을 for_each로 전개합니다:

```hcl
# variables.tf
variable "admin_cidr" {
  type = list(string)
  default = ["203.0.113.0/24", "198.51.100.0/24"]
}

# main.tf
for_each = toset(var.admin_cidr)
remote_ip_prefix = each.value
```

## 환경별 작업 흐름

### 1. 변수 주입 (tfvars)
```bash
# environments/dev.tfvars
environment = "dev"
vpc_name = "dev-vpc"
vpc_cidr = "10.0.0.0/16"
k8s_version = "v1.32.8"
# ... 환경별 변수
```

### 2. 모듈 호출 (environment 모듈)
```hcl
# modules/environment/main.tf
module "vpc" {
  source = "../vpc"
  vpc_name = var.vpc_name
  # ...
}

module "ske_cluster" {
  source = "../ske-cluster"
  # ...
}
```

### 3. 배포 실행
```bash
cd environments && \
  AWS_ACCESS_KEY_ID="$SCP_TF_ACCESS_KEY" \
  AWS_SECRET_ACCESS_KEY="$SCP_TF_SECRET_KEY" \
  tofu plan -var-file=dev.tfvars -parallelism=3
```

## 외부 IP 관리 (locals_cidr.tf)

`environment/locals_cidr.tf`에서 외부 IP를 중앙 관리합니다:

```hcl
locals {
  # Squid NAT GW 아웃바운드 IP
  squid_egress_ip_rules = [
    { ip = "203.0.113.100", port = 43128 }
  ]
  
  # 관리자 CIDR (IGW 방화벽, Bastion SG)
  admin_cidr_list = ["203.0.113.0/24"]
  
  # 사용자 접근 CIDR (LB 방화벽)
  user_access_cidr = ["198.51.100.0/24"]
}
```

이 locals를 기반으로:
- `igw_firewall_rules` 자동 생성
- `bastion_admin_cidr` 자동 설정
- `squid_allowed_cidrs` 자동 설정

## 리소스 간 의존성

```
vpc/ (기본)
  ├── security/ (vpc 기반)
  └── ske-cluster/ (vpc, keypair 기반)
      └── environment/ (모든 모듈 조합)

database/ (독립)
bastion/ (keypair 기반)
load-balancer/ (vpc 기반)
object-storage/ (독립)
iam/ (독립)
keypair/ (독립)
```

## 만들기, 계획, 검증

```bash
# 1. 초기화
tofu init

# 2. 포맷 검사
tofu fmt -recursive .

# 3. 유효성 검사
tofu validate

# 4. 보안 정책 테스트
opa test policies/opa/ -v
conftest test -p policies/conftest/ <(tofu plan -json)

# 5. 계획
tofu plan -parallelism=3 -var-file=dev.tfvars

# 6. 적용
tofu apply -parallelism=3 -var-file=dev.tfvars
```

## 주요 제약 사항

| 제약 | 세부 사항 |
|-----|----------|
| **리전** | kr-west1, kr-east1 만 허용. 다른 리전 금지 |
| **서브넷 타입** | GENERAL 만 사용. PUBLIC, PRIVATE 금지 |
| **IGW 타입** | IGW 사용. GGW, SIGW는 특수 용도 |
| **프로토콜** | tcp, udp, icmp, null (모두). ALL 금지 |
| **서버 이름 길이** | 20자 이하 (SCP API 제약) |
| **로깅** | 로깅 스토리지 미연결 시 loggable=false |
| **태그** | environment, team, managed-by 필수 |

## 문제 해결

자주 발생하는 이슈는 `docs/provisioning-issues.md` 참조.

주요 이슈:
- **HMAC 401**: providers.tf에 account_id 설정 금지
- **SG 프로토콜 오류**: ALL 대신 null, tcp, udp, icmp 사용
- **LB CREATING 에러**: time_sleep으로 90초 대기 필수
- **SKE 노드 pending**: 노드 풀 OS 이미지 ID 유효성 확인

## 참고 문서

- 각 모듈: `<module>/AGENTS.md`
- 루트 컨텍스트: `../AGENTS.md`
- 모듈 README: `README.md`
