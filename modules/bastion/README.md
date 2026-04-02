# Bastion 모듈

SCP 퍼블릭 서브넷에 관리자용 점프 서버(Bastion Host)를 생성합니다.
`bastion_type`으로 K8s 관리용(`k8s-mgr`)과 DB 전용(`db`) 두 가지 용도를 지원합니다.

---

## 생성 리소스

| SCP 리소스 | 설명 |
|-----------|------|
| `samsungcloudplatformv2_security_group_security_group` | Bastion 전용 보안 그룹 |
| `samsungcloudplatformv2_security_group_security_group_rule` (ingress) | 관리자 CIDR별 SSH 인바운드 규칙 |
| `samsungcloudplatformv2_security_group_security_group_rule` (egress) | 아웃바운드 규칙 (egress_rules 변수로 주입) |
| `samsungcloudplatformv2_vpc_publicip` | Bastion 공인 IP (IGW 타입) |
| `samsungcloudplatformv2_virtualserver_server` | Bastion VM 인스턴스 |

---

## 입력 변수

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `environment` | `string` | — | 필수 | 배포 환경 (`dev`, `staging`, `prod`) |
| `bastion_type` | `string` | — | 필수 | Bastion 용도 (`k8s-mgr` 또는 `db`) |
| `public_subnet_id` | `string` | — | 필수 | Bastion VM을 배치할 퍼블릭 서브넷 ID |
| `keypair_name` | `string` | — | 필수 | Bastion VM SSH 키페어 이름 |
| `admin_cidr` | `list(string)` | `[]` | 선택 | SSH 접근 허용 관리자 CIDR 목록 |
| `bastion_spec` | `string` | `"s1.large"` | 선택 | VM 서버 타입 (SCP 형식: `s1v{cpu}m{mem}`) |
| `bastion_image_id` | `string` | `""` | 선택 | VM 이미지 ID (SCP 콘솔에서 확인) |
| `egress_rules` | `list(object)` | `[]` | 선택 | 아웃바운드 트래픽 허용 규칙 |
| `tags` | `map(string)` | `{}` | 선택 | 공통 태그 |

### egress_rules 객체 스키마

```hcl
object({
  description = optional(string, "")  # 규칙 설명
  protocol    = string                 # TCP, UDP, ICMP
  from_port   = number                 # 시작 포트
  to_port     = number                 # 종료 포트
  cidr        = string                 # 대상 CIDR
})
```

---

## 출력 값

| 출력명 | 타입 | 설명 |
|--------|------|------|
| `bastion_id` | `string` | Bastion VM 인스턴스 ID |
| `bastion_public_ip` | `string` | Bastion 공인 IP 주소 (IGW 방화벽 규칙 등록용) |
| `bastion_security_group_id` | `string` | Bastion 보안 그룹 ID |

---

## 사용 예시

### K8s 관리용 Bastion (Bastion-WAS)

```hcl
module "bastion_k8s_mgr" {
  source = "../modules/bastion"

  environment      = "dev"
  bastion_type     = "k8s-mgr"
  bastion_spec     = "s1v2m4"
  public_subnet_id = module.vpc.public_subnet_ids[0]
  keypair_name     = module.keypair_bastion.name
  bastion_image_id = var.bastion_image_id
  admin_cidr       = ["203.0.113.10/32"]

  egress_rules = [
    {
      description = "K8s API 서버 접속 허용"
      protocol    = "TCP"
      from_port   = 6443
      to_port     = 6443
      cidr        = "10.0.10.0/24"  # K8s 서브넷
    },
    {
      description = "K8s HTTPS 접속 허용"
      protocol    = "TCP"
      from_port   = 443
      to_port     = 443
      cidr        = "10.0.10.0/24"
    },
    {
      description = "Squid 프록시 경유 허용"
      protocol    = "TCP"
      from_port   = 43128
      to_port     = 43128
      cidr        = "10.0.30.0/24"  # 프록시 서브넷
    }
  ]

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }

  depends_on = [module.vpc]
}
```

### DB 전용 Bastion (Bastion-DB)

```hcl
module "bastion_db" {
  source = "../modules/bastion"

  environment      = "dev"
  bastion_type     = "db"
  bastion_spec     = "s1v2m4"
  public_subnet_id = module.vpc.public_subnet_ids[0]
  keypair_name     = module.keypair_bastion.name
  bastion_image_id = var.bastion_image_id
  admin_cidr       = ["203.0.113.10/32"]

  egress_rules = [
    {
      description = "DB 서브넷으로 EPAS 접속 허용"
      protocol    = "TCP"
      from_port   = 5444
      to_port     = 5444
      cidr        = "10.0.20.0/24"  # DB 서브넷
    },
    {
      description = "DB 서브넷으로 Redis 접속 허용"
      protocol    = "TCP"
      from_port   = 6379
      to_port     = 6379
      cidr        = "10.0.20.0/24"
    }
  ]

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }
}
```

### SSH 접속 방법

```bash
# 키 파일 저장 (최초 1회)
tofu output -raw bastion_private_key > ~/.ssh/dev-bastion.pem
chmod 600 ~/.ssh/dev-bastion.pem

# Bastion-WAS 접속
ssh -i ~/.ssh/dev-bastion.pem ubuntu@<bastion_k8s_mgr_public_ip>

# Bastion 경유 K8s 노드 접속
ssh -i ~/.ssh/dev-bastion.pem -J ubuntu@<bastion_public_ip> ubuntu@<k8s_node_ip>
```

---

## 주의사항 및 제약사항

- **bastion_type**: `k8s-mgr`과 `db` 중 하나만 허용됩니다. 각 환경에 두 개의 Bastion을 분리 운영하는 것을 권장합니다.
- **보안 그룹**: 이 모듈은 자체 보안 그룹을 생성합니다. `environment/main.tf`의 `sg_bastion_was`, `sg_bastion_db`는 별도로 관리됩니다.
- **공인 IP 타입**: Bastion 공인 IP는 `IGW` 타입으로 고정됩니다. IGW 방화벽에 해당 IP를 기반으로 인바운드 규칙을 추가해야 인터넷에서 접근 가능합니다.
- **부팅 디스크**: 16GB SSD로 고정되어 있습니다 (SCP 최솟값 기준).
- **bastion_spec 형식**: SCP VM 서버 타입은 `s1v{cpu}m{mem}` 형식을 사용하세요. `s1.large` 형식은 허용되지 않습니다.
- **admin_cidr이 빈 리스트인 경우**: SSH 인바운드 규칙이 생성되지 않아 접속이 불가능합니다. 최소 1개의 CIDR을 반드시 지정하세요.
