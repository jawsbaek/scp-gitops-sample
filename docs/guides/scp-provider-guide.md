# SCP Provider v2 사용 가이드

> `samsungcloudplatformv2` v3.1.7 + OpenTofu 1.11.5 기준.
> SCP 환경 프로비저닝 시 자주 발생하는 실수와 올바른 패턴을 정리합니다.

---

## 목차

1. [Provider 기본 설정](#1-provider-기본-설정)
2. [서버 타입 형식 가이드](#2-서버-타입-형식-가이드)
3. [리소스별 올바른 패턴](#3-리소스별-올바른-패턴)
4. [SCP API 제약사항](#4-scp-api-제약사항)
5. [네트워킹 리소스 의존성 그래프](#5-네트워킹-리소스-의존성-그래프)
6. [상태 파일 백엔드 설정](#6-상태-파일-백엔드-설정)
7. [핵심 이슈 TOP 10 요약](#7-핵심-이슈-top-10-요약)

---

## 1. Provider 기본 설정

### 올바른 providers.tf

```hcl
terraform {
  required_version = ">= 1.8"
  required_providers {
    samsungcloudplatformv2 = {
      source  = "SamsungSDSCloud/samsungcloudplatformv2"
      version = "~> 3.1"
    }
  }
}

provider "samsungcloudplatformv2" {
  auth_url       = "https://iam.example-cloud.com/v1"
  default_region = var.region
  # ⚠️ account_id 절대 설정 금지 — HMAC 서명 방식으로 전환되어 모든 API 401 반환
}
```

### 자격 증명 설정

자격 증명은 코드에 절대 하드코딩하지 않습니다. 두 가지 방법 중 하나를 사용하세요.

**방법 1: 환경변수 (CI/CD 권장)**

```bash
export SCP_ACCESS_KEY_ID="your-access-key"
export SCP_SECRET_ACCESS_KEY="your-secret-key"
```

**방법 2: ~/.scpconf (로컬 개발 권장)**

```ini
[default]
access_key_id     = your-access-key
secret_access_key = your-secret-key
```

### 허용 리전

SCP v2가 제공하는 리전은 두 곳뿐입니다. 이외 리전은 API 오류를 유발합니다.

| 리전명 | 위치 | 용도 |
|--------|------|------|
| `kr-west1` | 수도권 서부 | 기본 리전 (주 서비스) |
| `kr-east1` | 동부 | DR / 다중 리전 |

> **주의**: `kr-west2`, `kr-central`, `ap-northeast` 등은 SCP v2 미제공 리전입니다.

---

## 2. 서버 타입 형식 가이드

SCP v2는 서버 타입 이름에 고유한 형식을 사용합니다. 기존 AWS/GCP 스타일의 이름은 API에서 거부됩니다.

### VM (가상 서버)

형식: `s1v{vCore}m{GB}`

```hcl
# 올바른 예시
server_type = "s1v2m4"   # 2 vCore, 4GB RAM
server_type = "s1v4m8"   # 4 vCore, 8GB RAM
server_type = "s1v8m16"  # 8 vCore, 16GB RAM
server_type = "s1v16m32" # 16 vCore, 32GB RAM

# 잘못된 예시 (400 오류 발생)
server_type = "s1.large"    # ❌ AWS 스타일
server_type = "n1-standard" # ❌ GCP 스타일
server_type = "t3.medium"   # ❌ 미지원 형식
```

### DBaaS 서버 타입

| 시리즈 | 형식 | 예시 | 특징 |
|--------|------|------|------|
| 표준 (Intel Ice Lake) | `db1v{cpu}m{mem}` | `db1v2m4`, `db1v4m8` | 최대 16vCPU/256GB |
| 대용량 (Intel Sapphire Rapids) | `dbh2v{cpu}m{mem}` | `dbh2v24m48` | 최대 128vCPU/1536GB |

### SKE 노드 풀 타입

SKE 노드 풀도 동일한 `s1v{cpu}m{mem}` 형식을 사용합니다.

```hcl
resource "samsungcloudplatformv2_ske_cluster_node_pool" "app" {
  server_type = "s1v4m8"  # 4vCore 8GB
}
```

---

## 3. 리소스별 올바른 패턴

### VPC 및 서브넷

```hcl
# VPC
resource "samsungcloudplatformv2_vpc_vpc" "main" {
  name        = "dev-vpc"
  ipv4_cidr   = "10.0.0.0/16"
  description = "개발 환경 VPC"

  tags = {
    environment = "dev"
    managed-by  = "tofu"
    team        = "platform"
  }
}

# 서브넷 — type은 반드시 "GENERAL" 사용
resource "samsungcloudplatformv2_vpc_subnet" "public" {
  vpc_id      = samsungcloudplatformv2_vpc_vpc.main.id
  name        = "dev-pub-subnet"  # 최대 20자 제한 주의
  ipv4_cidr   = "10.0.1.0/24"
  type        = "GENERAL"         # ✅ PUBLIC/PRIVATE 사용 금지
  description = "퍼블릭 서브넷"
}

# 잘못된 예 — 400 오류 발생
resource "samsungcloudplatformv2_vpc_subnet" "wrong" {
  type = "PUBLIC"   # ❌ 미지원
  type = "PRIVATE"  # ❌ 미지원
}
```

### 인터넷 게이트웨이 (IGW)

```hcl
resource "samsungcloudplatformv2_vpc_internet_gateway" "main" {
  vpc_id      = samsungcloudplatformv2_vpc_vpc.main.id
  name        = "dev-igw"
  type        = "IGW"     # ✅ PUBLIC 사용 금지
  description = "인터넷 게이트웨이"

  # ⚠️ firewall_loggable=true는 SCP 로그 스토리지 연결 선행 필요
  # 로그 스토리지 미설정 환경에서는 반드시 false
  firewall_loggable = false

  depends_on = [samsungcloudplatformv2_vpc_vpc.main]
}

# 잘못된 예
resource "samsungcloudplatformv2_vpc_internet_gateway" "wrong" {
  type              = "PUBLIC"  # ❌ 400 오류
  firewall_loggable = true      # ❌ 로그 스토리지 미설정 시 400 오류
}
```

### 방화벽 규칙 (IGW Firewall)

```hcl
# IGW 방화벽 규칙 — 반드시 순차 생성 (병렬 생성 시 DEPLOYING 충돌)
resource "samsungcloudplatformv2_firewall_firewall_rule" "ssh" {
  internet_gateway_id = samsungcloudplatformv2_vpc_internet_gateway.main.id
  direction           = "INBOUND"
  action              = "ALLOW"
  priority            = 100

  # ✅ 구체적인 CIDR 명시 필수 — 0.0.0.0/0 사용 금지
  source_addresses      = ["203.0.113.0/24"]  # 사무실 IP 대역
  destination_addresses = ["10.0.1.0/24"]

  protocol    = "tcp"
  port_range  = "22"
  description = "SSH 접근 허용"

  # 방화벽 규칙 간 의존성으로 순서 보장
  depends_on = [samsungcloudplatformv2_vpc_internet_gateway.main]
}

# 잘못된 예
resource "samsungcloudplatformv2_firewall_firewall_rule" "wrong" {
  source_addresses = ["0.0.0.0/0"]  # ❌ SCP IGW 방화벽에서 와일드카드 CIDR 금지
}
```

### 보안 그룹 (Security Group)

```hcl
resource "samsungcloudplatformv2_security_group_security_group" "app" {
  vpc_id      = samsungcloudplatformv2_vpc_vpc.main.id
  name        = "dev-app-sg"
  description = "앱 서버 보안 그룹"

  # ⚠️ loggable=true는 SCP 로그 스토리지 연결 선행 필요
  loggable = false

  depends_on = [samsungcloudplatformv2_vpc_vpc.main]
}

# SG 규칙 — for_each 패턴으로 CIDR 다중 블록 처리
locals {
  admin_rules = {
    for idx, cidr in var.admin_cidr :
    "admin-ssh-${idx}" => {
      direction   = "INBOUND"
      protocol    = "tcp"   # ✅ 소문자, null = 전체 허용
      port_range  = "22"
      cidr        = cidr
    }
  }
}

resource "samsungcloudplatformv2_security_group_security_group_rule" "admin" {
  for_each = local.admin_rules

  security_group_id = samsungcloudplatformv2_security_group_security_group.app.id
  direction         = each.value.direction
  protocol          = each.value.protocol
  port_range        = each.value.port_range
  cidr              = each.value.cidr

  # SG 규칙 간 병렬 생성 시 레이스 컨디션 주의
  depends_on = [samsungcloudplatformv2_security_group_security_group.app]
}

# 잘못된 예
resource "samsungcloudplatformv2_security_group_security_group_rule" "wrong" {
  protocol = "ALL"  # ❌ 미지원 — null을 사용하거나 tcp/udp/icmp 명시
  loggable = true   # ❌ 로그 스토리지 미설정 시 404 오류
}
```

### VM (가상 서버)

```hcl
resource "samsungcloudplatformv2_virtualserver_virtual_server" "bastion" {
  name        = "dev-bastion"
  server_type = "s1v2m4"
  vpc_id      = samsungcloudplatformv2_vpc_vpc.main.id
  subnet_id   = samsungcloudplatformv2_vpc_subnet.public.id
  image_id    = var.bastion_image_id  # SCP 콘솔에서 조회 필요

  # ✅ state 필드 필수 — 누락 시 400 오류
  state = "ACTIVE"

  boot_volume {
    # ✅ 8GB 배수만 허용, 최솟값 16GB
    size = 16  # 16, 24, 32, 40, 48 ... (8 배수)
    type = "SSD"
  }

  keypair_name = var.bastion_keypair_name

  tags = {
    environment = "dev"
    managed-by  = "tofu"
    team        = "platform"
  }

  depends_on = [
    samsungcloudplatformv2_security_group_security_group.bastion,
    samsungcloudplatformv2_vpc_subnet.public,
  ]
}

# 잘못된 예
resource "samsungcloudplatformv2_virtualserver_virtual_server" "wrong" {
  # state 필드 누락 → 400 "Invalid server state" 오류
  boot_volume {
    size = 20  # ❌ 8GB 배수 아님 → 400 오류 (16 또는 24 사용)
  }
}
```

### 키페어

```hcl
resource "samsungcloudplatformv2_keypair_keypair" "dev" {
  name = "dev-bastion-key"
  # public_key 미지정 시 SCP에서 새 키페어 생성
  # public_key = file("~/.ssh/id_rsa.pub")  # 기존 키 import 시
}

# ⚠️ 키페어 관리 주의사항:
# 1. SCP는 terraform import 미지원 — 콘솔에 이미 존재하면 409 Conflict
#    → SCP 콘솔에서 삭제 후 tofu apply
# 2. rename API 미지원 — 이름 변경 시 destroy/recreate 필요
# 3. state stale 발생 시: tofu state rm module.keypair.samsungcloudplatformv2_keypair_keypair.main
```

### SKE 클러스터

```hcl
resource "samsungcloudplatformv2_ske_cluster_cluster" "main" {
  name       = "dev-cluster"
  vpc_id     = samsungcloudplatformv2_vpc_vpc.main.id
  subnet_id  = samsungcloudplatformv2_vpc_subnet.k8s.id

  # ✅ SCP에서 지원하는 버전만 허용 (콘솔에서 확인 필요)
  # v1.33.5, v1.32.8 등 최신 버전은 SCP 지원 여부 확인 후 사용
  kubernetes_version = "v1.32.8"

  # cluster_volume_id: SKE 클러스터 전용 볼륨 (콘솔에서 생성 후 ID 입력)
  # cluster_volume_id = var.cluster_volume_id

  tags = {
    environment = "dev"
    managed-by  = "tofu"
    team        = "platform"
  }

  depends_on = [
    samsungcloudplatformv2_vpc_subnet.k8s,
  ]
}

resource "samsungcloudplatformv2_ske_cluster_node_pool" "app" {
  cluster_id  = samsungcloudplatformv2_ske_cluster_cluster.main.id
  name        = "app-pool"
  server_type = "s1v4m8"
  node_count  = 2

  auto_scale {
    enabled  = true
    min_size = 1
    max_size = 5
  }

  depends_on = [samsungcloudplatformv2_ske_cluster_cluster.main]
}
```

---

## 4. SCP API 제약사항

### 레이트 리밋 (429 Too Many Requests)

SCP API는 병렬 요청에 엄격한 레이트 리밋을 적용합니다.

```bash
# ✅ 항상 parallelism 제한 사용
tofu apply -parallelism=3 -var-file=dev.tfvars

# Makefile을 통한 실행 시 자동 적용됨
/usr/bin/make apply ENV=dev
```

| 상황 | 권장 parallelism |
|------|-----------------|
| 일반 apply | 3 |
| 방화벽 규칙 생성 | 1 |
| state refresh | 3 |
| 대규모 destroy | 2 |

### API 허용값 빠른 참조

| 리소스 | 필드 | 잘못된 값 | 올바른 값 |
|--------|------|-----------|-----------|
| `vpc_subnet` | `type` | `PUBLIC`, `PRIVATE` | `GENERAL` |
| `internet_gateway` | `type` | `PUBLIC` | `IGW` |
| `security_group_rule` | `protocol` | `ALL` | `null` (전체) / `tcp` / `udp` / `icmp` |
| `internet_gateway` (방화벽) | `source/destination` | `0.0.0.0/0` | 구체적 CIDR 명시 |
| `virtual_server` | `boot_volume.size` | 홀수 또는 8 미배수 | 8 배수 (최소 16) |
| `virtual_server` | `state` (필수) | 누락 | `"ACTIVE"` |
| `security_group` | `loggable` | `true` (로그 미설정) | `false` |

### 이름 길이 제한

| 리소스 | 최대 길이 | 예시 |
|--------|-----------|------|
| 서브넷 이름 | 20자 | `dev-k8s-sub` (11자) |
| 서버 이름 | 일반적으로 50자 | `dev-bastion-01` |
| 보안 그룹 이름 | 일반적으로 50자 | `dev-app-sg` |

### 로드 밸런서 주의사항

SCP LB API v1.2는 2026-03-31부로 deprecated 상태입니다. Terraform으로 LB 생성 시 ERROR 상태가 반복됩니다.

```hcl
# 우회책: LB는 Terraform 관리에서 제외하고 SCP 콘솔로 수동 생성
variable "enable_user_lb" {
  description = "사용자 LB 활성화 (SCP LB API v1.2 deprecated로 콘솔 수동 생성 권장)"
  default     = false
}
```

---

## 5. 네트워킹 리소스 의존성 그래프

SCP 네트워킹 리소스는 반드시 아래 순서로 생성해야 합니다. `depends_on`을 명시하지 않으면 레이스 컨디션으로 400/404 오류가 발생합니다.

```
VPC
 └── 서브넷 (GENERAL × 최대 3개)
      └── IGW (인터넷 게이트웨이)
           └── IGW 방화벽 규칙 (순차 생성, parallelism=1 권장)
 └── NAT Gateway
 └── 보안 그룹
      └── 보안 그룹 규칙
           └── VM / SKE 클러스터
                └── 로드 밸런서 (콘솔 수동 생성 권장)
```

### Terraform 의존성 선언 예시

```hcl
module "security" {
  source = "../modules/security"

  # ✅ VPC 모듈이 완전히 완료된 후 SG 생성
  depends_on = [module.vpc]
}

module "ske_cluster" {
  source = "../modules/ske-cluster"

  depends_on = [
    module.vpc,
    module.security,
  ]
}
```

### VPC당 서브넷 쿼터

dev 환경 기준 VPC당 GENERAL 서브넷 최대 3개 제한이 있습니다.

```
dev-pub-subnet  (퍼블릭 — bastion, squid)
dev-k8s-subnet  (SKE 클러스터 노드)
dev-db-subnet   (DBaaS)
```

추가 서브넷이 필요하면 SCP 콘솔에서 쿼터 증설 요청이 필요합니다.

---

## 6. 상태 파일 백엔드 설정

SCP Object Storage는 S3 호환 API를 제공합니다. `endpoint` (deprecated) 대신 `endpoints.s3`를 사용합니다.

```hcl
# environments/backend.tf
terraform {
  backend "s3" {
    endpoints = {
      s3 = "https://service.example-cloud.com"
    }
    bucket = "scp-gitops-tfstate-dev"
    key    = "dev/terraform.tfstate"
    region = "kr-west1"

    # SCP Object Storage 필수 설정
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    force_path_style            = true

    # 암호화 필수
    encrypt       = true
    sse_algorithm = "AES256"
  }
}
```

백엔드 인증은 SCP Provider 자격 증명과 **별도**로 S3 환경변수를 사용합니다.

```bash
# S3 백엔드 인증 (SCP Object Storage)
export AWS_ACCESS_KEY_ID="$SCP_TF_ACCESS_KEY"
export AWS_SECRET_ACCESS_KEY="$SCP_TF_SECRET_KEY"

tofu init
```

---

## 7. 핵심 이슈 TOP 10 요약

전체 이슈 목록은 [`docs/provisioning-issues.md`](../provisioning-issues.md)를 참조하세요.
아래는 처음 프로비저닝 시 반드시 알아야 할 10개입니다.

| 순위 | 이슈 ID | 제목 | 핵심 해결책 |
|------|---------|------|-------------|
| 1 | P-01 | `account_id` 설정 시 401 | `providers.tf`에서 `account_id` 줄 주석 처리 |
| 2 | P-35 | VM `state` 필드 누락 → "Invalid server state" | `state = "ACTIVE"` 필수 명시 |
| 3 | P-34 | `boot_volume.size` 8GB 배수 위반 | 16, 24, 32... (8 배수, 최소 16) |
| 4 | P-02/04 | 서브넷·IGW 타입 오류 400 | 서브넷 `GENERAL`, IGW `IGW` |
| 5 | P-08 | SG 프로토콜 `ALL` 미지원 | `null` (전체 허용) 또는 `tcp`/`udp`/`icmp` |
| 6 | P-40/45 | IGW 방화벽 0.0.0.0/0 금지 / DEPLOYING 충돌 | 구체적 CIDR 명시, `-parallelism=1` |
| 7 | P-30/42/47 | SCP API 429 Too Many Requests | `-parallelism=3` 항상 적용 |
| 8 | P-23 | 키페어 409 Conflict, import 미지원 | SCP 콘솔에서 삭제 후 `tofu apply` |
| 9 | P-43 | LB API v1.2 deprecated → ERROR 반복 | `enable_user_lb = false`, 콘솔 수동 생성 |
| 10 | P-05/07 | `loggable=true` → 400/404 | 로그 스토리지 미연결 환경에서 `false` |

---

## 관련 문서

| 문서 | 내용 |
|------|------|
| [provisioning-issues.md](../provisioning-issues.md) | P-01~P-48 전체 이슈 상세 |
| [ARCHITECTURE.md](../ARCHITECTURE.md) | SCP Provider 리소스 전체 목록 |
| [image-id-guide.md](./image-id-guide.md) | SCP 이미지 ID 조회 방법 |
| [policy-development-guide.md](./policy-development-guide.md) | 정책 개발 가이드 |

---

> 마지막 업데이트: 2026-03-09
