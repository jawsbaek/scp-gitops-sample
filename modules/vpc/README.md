# VPC 모듈

SCP(Samsung Cloud Platform) VPC, 서브넷, Internet Gateway, NAT Gateway를 생성합니다.
모든 네트워크 리소스의 기반이 되는 Foundation 모듈입니다.

---

## 생성 리소스

| SCP 리소스 | 설명 |
|-----------|------|
| `samsungcloudplatformv2_vpc_vpc` | VPC 본체 |
| `samsungcloudplatformv2_vpc_subnet` (public) | 퍼블릭 서브넷 (count) |
| `samsungcloudplatformv2_vpc_subnet` (private) | 프라이빗 서브넷 (count) |
| `samsungcloudplatformv2_vpc_internet_gateway` | Internet Gateway (조건부) |
| `samsungcloudplatformv2_vpc_publicip` (nat) | NAT Gateway용 공인 IP (조건부) |
| `samsungcloudplatformv2_vpc_nat_gateway` (main) | 일반 NAT Gateway (조건부) |
| `samsungcloudplatformv2_vpc_publicip` (proxy_nat) | 프록시 전용 NAT 공인 IP (조건부) |
| `samsungcloudplatformv2_vpc_nat_gateway` (proxy) | 프록시 서브넷 전용 NAT Gateway (조건부) |

모든 리소스에 `lifecycle { prevent_destroy = true }` 가 적용되어 있습니다.

---

## 입력 변수

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `vpc_name` | `string` | — | 필수 | VPC 이름 |
| `vpc_cidr` | `string` | `"10.0.0.0/16"` | 선택 | VPC CIDR 블록 |
| `environment` | `string` | — | 필수 | 배포 환경 (`dev`, `staging`, `prod`) |
| `public_subnets` | `list(object)` | `[]` | 선택 | 퍼블릭 서브넷 설정 목록 |
| `private_subnets` | `list(object)` | `[]` | 선택 | 프라이빗 서브넷 설정 목록 |
| `enable_nat_gateway` | `bool` | `true` | 선택 | NAT Gateway 활성화 여부 |
| `enable_proxy_nat_gateway` | `bool` | `false` | 선택 | 프록시 서브넷 전용 NAT Gateway 활성화 여부 |
| `enable_internet_gateway` | `bool` | `true` | 선택 | Internet Gateway 활성화 여부 |
| `internet_gateway_type` | `string` | `"IGW"` | 선택 | IGW 타입 (`IGW`, `GGW`, `SIGW`) |
| `public_ip_type` | `string` | `"PUBLIC"` | 선택 | NAT용 공인 IP 타입 |
| `tags` | `map(string)` | `{}` | 선택 | 공통 태그 |

### 서브넷 객체 스키마

```hcl
object({
  name              = string  # 서브넷 이름 (kebab-case 권장)
  cidr              = string  # 서브넷 CIDR
  availability_zone = string  # 가용 영역 (예: kr-west1-a)
})
```

---

## 출력 값

| 출력명 | 타입 | 설명 |
|--------|------|------|
| `vpc_id` | `string` | VPC ID |
| `vpc_name` | `string` | VPC 이름 |
| `vpc_cidr` | `string` | VPC CIDR 블록 |
| `public_subnet_ids` | `list(string)` | 퍼블릭 서브넷 ID 목록 |
| `public_subnet_cidrs` | `list(string)` | 퍼블릭 서브넷 CIDR 목록 |
| `private_subnet_ids` | `list(string)` | 프라이빗 서브넷 ID 목록 (순서 보존) |
| `private_subnet_cidrs` | `list(string)` | 프라이빗 서브넷 CIDR 목록 |
| `internet_gateway_id` | `string` | IGW ID (비활성화 시 `null`) |
| `nat_gateway_id` | `string` | NAT GW ID (비활성화 시 `null`) |
| `proxy_nat_gateway_id` | `string` | 프록시 전용 NAT GW ID (비활성화 시 `null`) |
| `proxy_nat_public_ip` | `string` | 프록시 NAT 공인 IP (IGW 방화벽 등록용) |
| `igw_firewall_id` | `string` | IGW 방화벽 ID (방화벽 규칙 등록용) |

---

## 사용 예시

```hcl
module "vpc" {
  source = "../modules/vpc"

  vpc_name    = "dev-vpc"
  vpc_cidr    = "10.0.0.0/16"
  environment = "dev"

  public_subnets = [
    {
      name              = "dev-public-1"
      cidr              = "10.0.1.0/24"
      availability_zone = "kr-west1-a"
    }
  ]

  private_subnets = [
    {
      name              = "dev-k8s-1"
      cidr              = "10.0.10.0/24"
      availability_zone = "kr-west1-a"
    },
    {
      name              = "dev-db-1"
      cidr              = "10.0.20.0/24"
      availability_zone = "kr-west1-a"
    },
    {
      name              = "dev-proxy-1"
      cidr              = "10.0.30.0/24"
      availability_zone = "kr-west1-a"
    }
  ]

  enable_nat_gateway       = true
  enable_proxy_nat_gateway = false  # Squid VM에 직접 공인 IP 할당하는 경우 false
  enable_internet_gateway  = true

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }
}

# 다른 모듈에서 참조
resource "example" "app" {
  vpc_id    = module.vpc.vpc_id
  subnet_id = module.vpc.private_subnet_ids[0]
}
```

### Squid Proxy NAT 활성화 예시 (staging/prod)

```hcl
module "vpc" {
  source = "../modules/vpc"

  # ...
  enable_proxy_nat_gateway = true  # Squid VM 전용 고정 출구 IP 확보
}

# IGW 방화벽 아웃바운드 규칙에 NAT 공인 IP 자동 등록
resource "samsungcloudplatformv2_firewall_firewall_rule" "egress" {
  for_each = toset(var.allowed_cidrs)

  firewall_id = module.vpc.igw_firewall_id
  firewall_rule_create = {
    direction      = "OUTBOUND"
    source_address = [module.vpc.proxy_nat_public_ip]
    # ...
  }
}
```

---

## 주의사항 및 제약사항

- **리전**: `kr-west1`, `kr-east1`만 허용됩니다. 다른 리전 사용 시 데이터 주권 정책 위반입니다.
- **CIDR 검증**: `vpc_cidr` 및 서브넷 CIDR은 유효한 IPv4 CIDR 형식이어야 합니다.
- **prevent_destroy**: VPC 및 모든 서브넷에 `prevent_destroy = true`가 적용되어 있습니다. dev/staging에서 삭제가 필요한 경우 해당 값을 `false`로 변경 후 진행하고, 완료 후 반드시 복원하세요.
- **서브넷 인덱스**: `environment/` 모듈에서 서브넷 참조는 인덱스 대신 이름 기반 lookup(`subnet_ids_by_name`)을 사용합니다. 서브넷 순서가 변경되어도 안전합니다.
- **IGW 방화벽**: `firewall_enabled = true`로 고정되어 있습니다. 방화벽 규칙은 `environment/main.tf`의 `samsungcloudplatformv2_firewall_firewall_rule` 리소스로 관리합니다.
- **NAT Gateway 배치**: 항상 첫 번째 퍼블릭 서브넷(`public_subnets[0]`)에 배치됩니다.
