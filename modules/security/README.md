# Security 모듈

SCP 보안 그룹(Security Group)과 인바운드/아웃바운드 규칙을 생성합니다.
다중 CIDR 블록을 `for_each`로 확장하여 규칙 하나당 CIDR별 개별 규칙을 자동 생성합니다.

---

## 생성 리소스

| SCP 리소스 | 설명 |
|-----------|------|
| `samsungcloudplatformv2_security_group_security_group` | 보안 그룹 본체 |
| `samsungcloudplatformv2_security_group_security_group_rule` (ingress) | 인바운드 규칙 (for_each) |
| `samsungcloudplatformv2_security_group_security_group_rule` (egress) | 아웃바운드 규칙 (for_each) |

---

## 입력 변수

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `sg_name` | `string` | — | 필수 | 보안 그룹 이름 |
| `environment` | `string` | — | 필수 | 배포 환경 (`dev`, `staging`, `prod`) |
| `description` | `string` | `""` | 선택 | 보안 그룹 설명 (기본값: 자동 생성) |
| `loggable` | `bool` | `false` | 선택 | 로깅 활성화 여부 (로그 스토리지 미설정 시 반드시 `false`) |
| `ingress_rules` | `list(object)` | `[]` | 선택 | 인바운드 트래픽 허용 규칙 목록 |
| `egress_rules` | `list(object)` | `[]` | 선택 | 아웃바운드 트래픽 허용 규칙 목록 |
| `tags` | `map(string)` | `{}` | 선택 | 공통 태그 |

### 규칙 객체 스키마 (ingress_rules / egress_rules)

```hcl
object({
  description = optional(string, "")         # 규칙 설명
  ethertype   = optional(string, "IPv4")     # IPv4 또는 IPv6
  protocol    = string                        # TCP, UDP, ICMP, ALL
  from_port   = optional(number, 0)           # 시작 포트 (ALL이면 무시)
  to_port     = optional(number, 0)           # 종료 포트 (ALL이면 무시)
  cidr_blocks = optional(list(string), [])   # CIDR 목록 (다중 CIDR 지원)
  sg_ids      = optional(list(string), [])   # 보안 그룹 ID 목록 (CIDR 미사용 시)
  priority    = optional(number, 100)         # 규칙 우선순위 (현재 미사용)
})
```

**다중 CIDR 처리**: `cidr_blocks`에 CIDR이 여러 개 있으면 CIDR별로 개별 규칙이 생성됩니다.
예시: `cidr_blocks = ["10.0.1.0/24", "10.0.2.0/24"]` → 규칙 2개 생성.

---

## 출력 값

| 출력명 | 타입 | 설명 |
|--------|------|------|
| `security_group_id` | `string` | 생성된 보안 그룹 ID |
| `security_group_name` | `string` | 생성된 보안 그룹 이름 |
| `ingress_rule_ids` | `list(string)` | 생성된 인바운드 규칙 ID 목록 |
| `egress_rule_ids` | `list(string)` | 생성된 아웃바운드 규칙 ID 목록 |

---

## 사용 예시

### 기본 사용법

```hcl
module "sg_app" {
  source = "../modules/security"

  sg_name     = "dev-app-sg"
  environment = "dev"
  description = "dev 환경 애플리케이션 보안 그룹"

  ingress_rules = [
    {
      description = "HTTPS 인바운드 허용"
      protocol    = "TCP"
      from_port   = 443
      to_port     = 443
      cidr_blocks = ["10.0.1.0/24"]
    },
    {
      description = "클러스터 내부 통신 허용"
      protocol    = "ALL"
      from_port   = 0
      to_port     = 0
      cidr_blocks = ["10.0.10.0/24"]
    }
  ]

  egress_rules = [
    {
      description = "EPAS DB 접속 허용"
      protocol    = "TCP"
      from_port   = 5444
      to_port     = 5444
      cidr_blocks = ["10.0.20.0/24"]
    }
  ]

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }
}
```

### 다중 CIDR 사용 예시

```hcl
module "sg_admin" {
  source = "../modules/security"

  sg_name     = "dev-admin-sg"
  environment = "dev"

  ingress_rules = [
    {
      description = "관리자 CIDR에서 SSH 허용 (다중 IP)"
      protocol    = "TCP"
      from_port   = 22
      to_port     = 22
      # 아래 CIDR 각각에 대해 개별 인바운드 규칙이 생성됩니다.
      cidr_blocks = [
        "203.0.113.10/32",
        "198.51.100.20/32"
      ]
    }
  ]

  egress_rules = []
}
```

### 다른 모듈에서 참조

```hcl
resource "samsungcloudplatformv2_ske_cluster" "main" {
  # ...
  security_group_id_list = [module.sg_app.security_group_id]
}
```

---

## 주의사항 및 제약사항

- **프로토콜 `ALL`**: SCP Provider는 `ALL` 프로토콜을 직접 지원하지 않습니다. 이 모듈은 `ALL`을 `null`(모든 프로토콜)로 자동 변환하고, 포트도 `null`로 처리합니다.
- **최소 권한 원칙**: `egress_rules`의 기본값은 빈 리스트입니다. 아웃바운드 규칙은 반드시 명시적으로 지정해야 합니다. `0.0.0.0/0` 사용은 SCP 정책에 위반됩니다.
- **로깅**: `loggable = true`는 SCP 로그 스토리지가 사전 설정된 경우에만 사용하세요. 그렇지 않으면 반드시 `false`로 설정하세요.
- **보안 그룹 기반 규칙**: `cidr_blocks`가 비어있고 `sg_ids`에 값이 있으면 보안 그룹 ID 기반 규칙(첫 번째 ID만 사용)이 생성됩니다.
- **규칙 키**: 내부적으로 `{rule_index}-{cidr_index}` 형식의 키를 사용합니다. 규칙 순서 변경 시 기존 규칙이 삭제 후 재생성될 수 있습니다.
