# SCP GitOps — Terraform 모듈 라이브러리

Samsung Cloud Platform(SCP) 기반 인프라를 코드로 관리하는 재사용 가능한 OpenTofu 모듈 라이브러리입니다.

- **IaC 도구**: OpenTofu v1.8.8 이상 (기본값). Terraform v1.11.x는 `TF=terraform` 명시 시 사용.
- **Provider**: `samsungcloudplatformv2` v3.1.7 (`SamsungSDSCloud/samsungcloudplatformv2`)
- **허용 리전**: `kr-west1`, `kr-east1` (SCP v2 제공 리전 전용 — 데이터 주권 정책)

---

## 모듈 카탈로그

| 모듈 | 경로 | 타입 | 역할 요약 |
|------|------|------|-----------|
| VPC | `vpc/` | Foundation | VPC, 서브넷, IGW, NAT Gateway |
| Security | `security/` | Foundation | 보안 그룹 및 규칙 (다중 CIDR 지원) |
| Keypair | `keypair/` | Foundation | VM SSH 키페어 생성 |
| IAM | `iam/` | Foundation | IAM 역할·정책·그룹 관리 |
| Bastion | `bastion/` | Feature | 관리자 점프 서버 (k8s-mgr / db 타입) |
| Load Balancer | `load-balancer/` | Feature | L4/L7 로드 밸런서, 서버 그룹, 리스너 |
| Database | `database/` | Feature | SCP DBaaS — EPAS(PostgreSQL), Redis |
| SKE Cluster | `ske-cluster/` | Feature | Samsung Kubernetes Engine 클러스터 |
| Squid Proxy | `squid-proxy/` | Feature | Air-gap Egress 프록시 서버 |
| Object Storage | `object-storage/` | Feature | S3 호환 버킷 (암호화, 버저닝) |
| Harbor Mirror | `harbor-mirror/` | Feature | registry.k8s.io → Harbor proxy cache |
| Environment | `environment/` | Composite | 위 모든 모듈을 조합하는 최상위 모듈 |

---

## 모듈 간 의존 관계

```mermaid
graph TD
    VPC["VPC\n(vpc/)"]
    SEC["Security\n(security/)"]
    KP["Keypair\n(keypair/)"]
    IAM["IAM\n(iam/)"]
    BAS["Bastion\n(bastion/)"]
    LB["Load Balancer\n(load-balancer/)"]
    DB["Database\n(database/)"]
    SKE["SKE Cluster\n(ske-cluster/)"]
    SQD["Squid Proxy\n(squid-proxy/)"]
    OBS["Object Storage\n(object-storage/)"]
    HBR["Harbor Mirror\n(harbor-mirror/)"]
    ENV["Environment\n(environment/)"]

    VPC --> SEC
    VPC --> BAS
    VPC --> LB
    VPC --> SKE
    VPC --> DB
    VPC --> SQD
    KP  --> BAS
    KP  --> SQD
    KP  --> SKE
    SEC --> SKE
    SEC --> DB
    SQD --> LB
    SKE --> LB

    ENV --> VPC
    ENV --> SEC
    ENV --> KP
    ENV --> BAS
    ENV --> LB
    ENV --> DB
    ENV --> SKE
    ENV --> SQD
    ENV --> HBR
```

**규칙**: VPC가 모든 리소스의 기반입니다. `environment/` 모듈은 나머지 모든 모듈을 조합하며, 각 환경(`dev/staging/prod`)의 진입점입니다.

---

## 디렉토리 구조

```
modules/
├── vpc/                # Foundation: 네트워크 기반
├── security/           # Foundation: 보안 그룹
├── keypair/            # Foundation: SSH 키페어
├── iam/                # Foundation: 접근 제어
├── bastion/            # Feature: 관리자 점프 서버
├── load-balancer/      # Feature: L4/L7 LB
├── database/           # Feature: DBaaS (EPAS, Redis)
├── ske-cluster/        # Feature: Kubernetes 클러스터
├── squid-proxy/        # Feature: Egress 프록시
├── object-storage/     # Feature: S3 호환 버킷
├── harbor-mirror/      # Feature: 이미지 레지스트리 미러
└── environment/        # Composite: 전체 환경 조합
```

---

## 환경별 사용법

모듈을 직접 호출하지 않고, `environments/` 디렉토리의 루트 모듈을 통해 환경별로 프로비저닝합니다.

```bash
cd environments

# 초기화 (백엔드 연결)
tofu init

# 변경 계획 확인
tofu plan -var-file=dev.tfvars

# 적용
tofu apply -var-file=dev.tfvars

# 특정 모듈만 업데이트 (예: 보안 그룹 변경)
tofu apply -var-file=dev.tfvars -target=module.sg_k8s_nodes

# Makefile 사용 (권장)
/usr/bin/make plan ENV=dev
/usr/bin/make apply ENV=dev
```

### 환경별 설정 파일

```
environments/
├── main.tf          # module "environment" 호출
├── providers.tf     # samsungcloudplatformv2 provider 설정
├── backend.tf       # SCP Object Storage S3 백엔드
├── dev.tfvars       # dev 환경 변수값
├── staging.tfvars   # staging 환경 변수값
└── prod.tfvars      # prod 환경 변수값
```

---

## 모듈 직접 호출 예시

개별 모듈을 다른 프로젝트에서 재사용할 때:

```hcl
# VPC 단독 생성
module "vpc" {
  source = "git::https://git.example.com/infra/scp-gitops.git//modules/vpc"

  vpc_name    = "my-vpc"
  vpc_cidr    = "10.10.0.0/16"
  environment = "dev"

  public_subnets = [
    { name = "pub-1", cidr = "10.10.1.0/24", availability_zone = "kr-west1-a" }
  ]
  private_subnets = [
    { name = "k8s-1",  cidr = "10.10.10.0/24", availability_zone = "kr-west1-a" },
    { name = "db-1",   cidr = "10.10.20.0/24", availability_zone = "kr-west1-a" }
  ]

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }
}

# 보안 그룹 생성 (VPC에 의존)
module "sg_app" {
  source = "git::https://git.example.com/infra/scp-gitops.git//modules/security"

  sg_name     = "dev-app-sg"
  environment = "dev"

  ingress_rules = [
    {
      description = "HTTPS 인바운드"
      protocol    = "TCP"
      from_port   = 443
      to_port     = 443
      cidr_blocks = ["10.10.1.0/24"]
    }
  ]
  egress_rules = [
    {
      description = "DB 접속 허용"
      protocol    = "TCP"
      from_port   = 5444
      to_port     = 5444
      cidr_blocks = ["10.10.20.0/24"]
    }
  ]
}
```

---

## 공통 변수 규칙

모든 모듈은 아래 변수를 공통으로 지원합니다.

| 변수명 | 타입 | 설명 |
|--------|------|------|
| `environment` | `string` | 배포 환경 (`dev`, `staging`, `prod`) |
| `tags` | `map(string)` | 공통 태그. `environment`, `team`, `managed-by` 필수 포함 |

### 필수 태그 예시

```hcl
tags = {
  environment = "dev"
  team        = "platform"
  managed-by  = "terraform"
}
```

---

## 네이밍 규칙

- **Terraform 변수명**: `snake_case`
- **SCP 리소스 이름**: `kebab-case` (예: `dev-k8s-nodes-sg`)
- **변수 설명**: 한국어 작성
- **출력명**: `{resource}_{attribute}` 형식 (예: `vpc_id`, `security_group_id`)
- **민감 정보**: `sensitive = true` 필수 (예: `private_key`, `db_admin_password`)

---

## 서버 타입 형식

SCP 서버 타입은 `s1.large` 형식이 **아닌** 아래 형식을 사용해야 합니다.

| 용도 | 형식 | 예시 |
|------|------|------|
| VM (Bastion, Squid 등) | `s1v{cpu}m{mem}` | `s1v2m4`, `s1v4m8` |
| DBaaS 표준 (Intel Ice Lake) | `db1v{cpu}m{mem}` | `db1v2m4`, `db1v4m8` |
| DBaaS 대용량 (Intel Sapphire Rapids) | `dbh2v{cpu}m{mem}` | `dbh2v24m48` |

---

## 새 모듈 추가 가이드라인

### 1. 디렉토리 생성

```bash
mkdir -p modules/my-service
touch modules/my-service/{main.tf,variables.tf,outputs.tf,README.md}
```

### 2. main.tf 구조

```hcl
# my-service 모듈 - [간단한 한 줄 설명]
terraform {
  required_version = ">= 1.11.0"
  required_providers {
    samsungcloudplatformv2 = {
      source  = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
      version = "3.1.7"
    }
  }
}

resource "samsungcloudplatformv2_..." "main" {
  # ...
  tags = merge(var.tags, {
    Name        = var.name
    environment = var.environment
    managed-by  = "terraform"
  })
}
```

### 3. 체크리스트

- [ ] `variables.tf`에 모든 변수 한국어 설명 포함
- [ ] `outputs.tf`에 다른 모듈이 참조할 ID/이름/엔드포인트 출력
- [ ] 민감 변수(`password`, `key`)에 `sensitive = true` 설정
- [ ] 허용 리전 validation 포함 (리전 변수가 있는 경우)
- [ ] 프로덕션 critical 리소스에 `lifecycle { prevent_destroy = true }` 설정
- [ ] 필수 태그(`environment`, `team`, `managed-by`) 포함
- [ ] 모듈 디렉토리에 README.md 작성
- [ ] `tofu validate` 및 `tofu fmt -check modules/my-service/` 검증

### 4. environment/ 모듈에 통합

```hcl
# modules/environment/main.tf에 추가
module "my_service" {
  source = "../my-service"
  count  = var.enable_my_service ? 1 : 0

  # ...
  tags = var.common_tags
  depends_on = [module.vpc]
}
```

---

## 트러블슈팅

```bash
# 모듈 유효성 검사
tofu validate

# 코드 포맷 확인
tofu fmt -check -recursive modules/

# 모듈 출력값 확인
tofu output -json

# 상태 파일 잠금 해제
tofu force-unlock <LOCK_ID>

# 의존 관계 시각화
tofu graph | dot -Tsvg > graph.svg

# 특정 모듈 상태만 새로고침
tofu apply -refresh-only -target=module.vpc
```

---

## 보안 준수 사항

| 항목 | 규칙 |
|------|------|
| 자격 증명 | 환경변수 또는 `~/.scpconf`만 사용. 코드 하드코딩 **절대 금지** |
| 허용 리전 | `kr-west1`, `kr-east1`만 허용 |
| 컨테이너 이미지 | `registry.example.com`만 허용. `latest` 태그 금지 |
| 상태 파일 | `encrypt = true`, `sse_algorithm = "AES256"` 필수 |
| 아웃바운드 | `0.0.0.0/0` 금지 — IP/CIDR 명시 필수 (SCP 정책) |

---

## 참고 자료

- [OpenTofu 공식 문서](https://opentofu.org/docs/)
- [SCP Provider v3.1.7](https://registry.terraform.io/providers/SamsungSDSCloud/samsungcloudplatformv2/3.1.7)
- [프로비저닝 가이드](../docs/PROVISIONING.md)
- [이미지 ID 조회 가이드](../docs/guides/image-id-guide.md)
- [보안 정책](../CLAUDE.md)
