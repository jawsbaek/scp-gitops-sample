# Environment 모듈

모든 Foundation/Feature 모듈을 조합하여 완전한 SCP 인프라 환경을 구성하는 최상위 Composite 모듈입니다.
`environments/` 디렉토리의 각 환경(`dev.tfvars`, `staging.tfvars`, `prod.tfvars`)에서 이 모듈을 호출합니다.

---

## 구성 요소

이 모듈은 다음 하위 모듈들을 조합합니다.

| 하위 모듈 인스턴스 | 소스 모듈 | 활성화 조건 |
|-------------------|-----------|------------|
| `module.vpc` | `../vpc` | 항상 |
| `module.sg_k8s_nodes` | `../security` | 항상 |
| `module.sg_db` | `../security` | 항상 |
| `module.sg_bastion_db` | `../security` | 항상 |
| `module.sg_bastion_was` | `../security` | 항상 |
| `module.sg_squid_lb` | `../security` | 항상 |
| `module.sg_user_lb` | `../security` | 항상 |
| `module.ske_cluster` | `../ske-cluster` | 항상 |
| `module.database_epas` | `../database` | `enable_epas = true` |
| `module.database_redis` | `../database` | `enable_redis = true` |
| `module.keypair_bastion` | `../keypair` | 항상 |
| `module.keypair_squid` | `../keypair` | `squid_enabled = true` |
| `module.bastion_k8s_mgr` | `../bastion` | 항상 |
| `module.bastion_db` | `../bastion` | 항상 |
| `module.squid_proxy` | `../squid-proxy` | `squid_enabled = true` |
| `module.load_balancer_squid` | `../load-balancer` | `squid_enabled && proxy_subnet_name != ""` |
| `module.load_balancer_user` | `../load-balancer` | `enable_user_lb = true` |
| `module.harbor_mirror` | `../harbor-mirror` | `harbor_enabled = true` |

IGW 방화벽 규칙(`samsungcloudplatformv2_firewall_firewall_rule`)도 이 모듈에서 직접 관리합니다.

---

## 네트워크 구조

```
인터넷
  │
  ▼
IGW (방화벽: admin_cidr → Bastion SSH, user_access_cidr → User LB HTTP/HTTPS)
  │
  ├── 퍼블릭 서브넷
  │     ├── Bastion-WAS (k8s-mgr)  ── SSH → K8s 서브넷
  │     ├── Bastion-DB             ── SSH/DB → DB 서브넷
  │     └── Squid Proxy VM         ── 포워드 프록시 → 인터넷
  │
  ├── K8s 서브넷 (프라이빗)
  │     └── SKE 클러스터 노드 풀
  │           └── Egress → Squid LB (포트 43128)
  │
  ├── DB 서브넷 (프라이빗)
  │     ├── EPAS 클러스터 (포트 5444)
  │     └── Redis 클러스터 (포트 6379)
  │
  └── Proxy 서브넷 (프라이빗)
        └── Squid LB (내부 NLB) → Squid Proxy VM
```

---

## 입력 변수

### 공통 설정

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `region` | `string` | — | 필수 | SCP 리전 (`kr-west1` 또는 `kr-east1`만 허용) |
| `account_id` | `string` | — | 필수 | SCP 프로젝트 ID |
| `environment` | `string` | — | 필수 | 배포 환경 (`dev`, `staging`, `prod`) |
| `common_tags` | `map(string)` | `{}` | 선택 | 모든 리소스에 적용할 공통 태그 |

### VPC 설정

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `vpc_name` | `string` | — | 필수 | VPC 이름 |
| `vpc_cidr` | `string` | — | 필수 | VPC CIDR 블록 |
| `public_subnets` | `list(object)` | — | 필수 | 퍼블릭 서브넷 설정 |
| `private_subnets` | `list(object)` | — | 필수 | 프라이빗 서브넷 설정 |
| `enable_nat_gateway` | `bool` | `false` | 선택 | NAT Gateway 활성화 |
| `enable_proxy_nat_gateway` | `bool` | `false` | 선택 | 프록시 전용 NAT Gateway 활성화 |

### 서브넷 역할 매핑 (이름 기반)

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `k8s_subnet_name` | `string` | — | 필수 | K8s 클러스터용 프라이빗 서브넷 이름 |
| `db_subnet_name` | `string` | — | 필수 | DB용 프라이빗 서브넷 이름 |
| `proxy_subnet_name` | `string` | `""` | 선택 | Squid LB용 서브넷 이름 (빈 문자열이면 Squid LB 비활성화) |
| `k8s_node_subnet_names` | `list(string)` | `[]` | 선택 | 멀티 AZ 노드 서브넷 이름 목록 |

### 네트워크 CIDR (보안 그룹 규칙용)

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `k8s_cidr` | `string` | — | 필수 | K8s 서브넷 CIDR |
| `db_cidr` | `string` | — | 필수 | DB 서브넷 CIDR |
| `public_cidr` | `string` | — | 필수 | 퍼블릭 서브넷 CIDR |
| `proxy_cidr` | `string` | — | 필수 | 프록시 서브넷 CIDR |

### SKE 클러스터 설정

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `cluster_name` | `string` | — | 필수 | SKE 클러스터 이름 |
| `k8s_version` | `string` | — | 필수 | Kubernetes 버전 (예: `v1.33.5`) |
| `node_pools` | `any` | — | 필수 | 노드 풀 설정 목록 |
| `cluster_volume_id` | `string` | `""` | 선택 | SKE 클러스터 볼륨 ID |
| `default_keypair_name` | `string` | — | 필수 | SKE 노드 기본 키페어 이름 |

### 데이터베이스 설정

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `enable_epas` | `bool` | `true` | 선택 | SCP DBaaS EPAS 생성 여부 |
| `db_spec` | `string` | — | 필수 | EPAS 인스턴스 사양 (예: `db1v2m4`) |
| `db_storage_size` | `number` | — | 필수 | EPAS 스토리지 크기 (GB) |
| `db_admin_password` | `string` (sensitive) | — | 필수 | DB 관리자 비밀번호 |
| `enable_redis` | `bool` | `true` | 선택 | SCP DBaaS Redis 생성 여부 |
| `redis_spec` | `string` | `"db.r1.large"` | 선택 | Redis 인스턴스 사양 |
| `enable_ha` | `bool` | `false` | 선택 | DB HA 활성화 (prod 권장) |
| `epas_engine_version_id` | `string` | `""` | 선택 | EPAS 엔진 버전 ID |
| `redis_engine_version_id` | `string` | `""` | 선택 | Redis 엔진 버전 ID |
| `epas_backup_retention_days` | `number` | `3` | 선택 | EPAS 백업 보존 일수 |
| `redis_backup_retention_days` | `number` | `1` | 선택 | Redis 백업 보존 일수 |

### Bastion / VM 설정

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `bastion_spec` | `string` | `"s1v2m4"` | 선택 | Bastion VM 서버 타입 |
| `bastion_image_id` | `string` | `""` | 선택 | Bastion VM 이미지 ID |
| `bastion_keypair_name` | `string` | `null` | 선택 | Bastion 키페어 이름 (미설정 시 자동 생성) |
| `admin_cidr` | `list(string)` | — | 필수 | 관리자 SSH 허용 CIDR 목록 |
| `user_access_cidr` | `list(string)` | — | 필수 | 사용자 접근 허용 CIDR 목록 |

### Squid Proxy 설정

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `squid_enabled` | `bool` | `true` | 선택 | Squid Proxy 활성화 여부 |
| `squid_spec` | `string` | `"s1v2m4"` | 선택 | Squid VM 서버 타입 |
| `ubuntu_image_id` | `string` | `""` | 선택 | Squid VM Ubuntu 이미지 ID |
| `squid_keypair_name` | `string` | `null` | 선택 | Squid 키페어 이름 (미설정 시 자동 생성) |

### 방화벽 설정

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `create_firewall` | `bool` | `false` | 선택 | IGW 방화벽 규칙 생성 여부 |
| `user_lb_ip` | `string` | `""` | 선택 | User LB 공인 IP (2단계 apply 시 입력) |
| `enable_user_lb` | `bool` | `false` | 선택 | User LB Terraform 관리 여부 |
| `harbor_enabled` | `bool` | `false` | 선택 | Harbor 미러 모듈 활성화 여부 |

---

## 출력 값

### VPC

| 출력명 | 설명 |
|--------|------|
| `vpc_id` | VPC ID |
| `vpc_cidr` | VPC CIDR |
| `public_subnet_ids` | 퍼블릭 서브넷 ID 목록 |
| `private_subnet_ids` | 프라이빗 서브넷 ID 목록 |
| `nat_gateway_id` | NAT GW ID |

### SKE 클러스터

| 출력명 | 설명 |
|--------|------|
| `cluster_id` | SKE 클러스터 ID |
| `cluster_name` | SKE 클러스터 이름 |
| `k8s_version` | 배포된 Kubernetes 버전 |

### 데이터베이스

| 출력명 | 설명 |
|--------|------|
| `epas_id` | EPAS 인스턴스 ID |
| `epas_endpoint` | EPAS Virtual IP |
| `epas_port` | EPAS 포트 (5444) |
| `redis_id` | Redis 인스턴스 ID |
| `redis_endpoint` | Redis 엔드포인트 |
| `redis_port` | Redis 포트 (6379) |

### 보안 그룹

| 출력명 | 설명 |
|--------|------|
| `cluster_sg_id` | K8s 노드 SG ID |
| `database_sg_id` | DB SG ID |
| `bastion_db_sg_id` | Bastion-DB SG ID |
| `bastion_was_sg_id` | Bastion-WAS SG ID |
| `squid_lb_sg_id` | Squid LB SG ID |
| `user_lb_sg_id` | User LB SG ID |

### Bastion

| 출력명 | 설명 |
|--------|------|
| `bastion_k8s_mgr_id` | K8s 관리용 Bastion VM ID |
| `bastion_k8s_mgr_public_ip` | K8s Bastion 공인 IP |
| `bastion_db_id` | DB 전용 Bastion VM ID |
| `bastion_db_public_ip` | DB Bastion 공인 IP |

### 키페어 (sensitive)

| 출력명 | 설명 |
|--------|------|
| `bastion_keypair_name` | Bastion 키페어 이름 |
| `bastion_private_key` | Bastion SSH 개인키 PEM (sensitive) |
| `squid_keypair_name` | Squid 키페어 이름 |
| `squid_private_key` | Squid SSH 개인키 PEM (sensitive) |

---

## 사용 예시

`environments/main.tf`에서의 일반적인 호출 패턴:

```hcl
module "environment" {
  source = "../modules/environment"

  region      = var.region
  account_id  = var.account_id
  environment = var.environment

  vpc_name = "${var.environment}-vpc"
  vpc_cidr = "10.0.0.0/16"

  public_subnets = [
    { name = "${var.environment}-public-1", cidr = "10.0.1.0/24", availability_zone = "kr-west1-a" }
  ]
  private_subnets = [
    { name = "${var.environment}-k8s-1",   cidr = "10.0.10.0/24", availability_zone = "kr-west1-a" },
    { name = "${var.environment}-db-1",    cidr = "10.0.20.0/24", availability_zone = "kr-west1-a" },
    { name = "${var.environment}-proxy-1", cidr = "10.0.30.0/24", availability_zone = "kr-west1-a" }
  ]

  k8s_subnet_name   = "${var.environment}-k8s-1"
  db_subnet_name    = "${var.environment}-db-1"
  proxy_subnet_name = "${var.environment}-proxy-1"

  k8s_cidr    = "10.0.10.0/24"
  db_cidr     = "10.0.20.0/24"
  public_cidr = "10.0.1.0/24"
  proxy_cidr  = "10.0.30.0/24"

  cluster_name         = "${var.environment}-cluster"
  k8s_version          = "v1.33.5"
  default_keypair_name = "${var.environment}-bastion-keypair"
  node_pools = [
    {
      name       = "default"
      node_count = 2
      node_spec  = "s1v4m8"
      disk_size  = 104
    }
  ]

  db_spec           = "db1v2m4"
  db_storage_size   = 100
  db_admin_password = var.db_admin_password

  admin_cidr       = var.admin_cidr
  user_access_cidr = var.user_access_cidr

  create_firewall = true
  squid_enabled   = true

  common_tags = {
    environment = var.environment
    team        = "platform"
    managed-by  = "terraform"
  }
}
```

---

## 주의사항 및 제약사항

- **2단계 apply**: User LB는 `enable_user_lb = false`(기본값)로 콘솔에서 수동 생성을 권장합니다. LB 생성 후 `user_lb_ip`에 공인 IP를 입력하면 IGW 방화벽 규칙이 자동 생성됩니다.
- **방화벽 규칙 순서**: IGW 방화벽 규칙은 `-parallelism=1` 또는 `-target` 옵션 없이는 동시 생성 시 충돌이 발생할 수 있습니다. `igw_ssh_bastion_db`는 `igw_ssh_bastion_k8s` 완료 후 생성됩니다.
- **Squid Egress IP 규칙**: `locals_cidr.tf`에서 `squid_egress_ip_rules`와 `squid_allowed_ips`를 관리합니다. SCP 정책상 `0.0.0.0/0` 금지로 인해 IGW 아웃바운드 규칙은 비활성화되어 있으며, Squid ACL로 대체합니다.
- **Harbor 미러**: `harbor_enabled = true`로 설정하려면 VPN 또는 Bastion 경유로 `registry.example.com`에 접근 가능한 상태여야 합니다.
- **DB 비밀번호**: `db_admin_password`는 `TF_VAR_db_admin_password` 환경변수로 주입하세요. `.tfvars`에 직접 기입 금지입니다.
