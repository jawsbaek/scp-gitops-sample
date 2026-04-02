# Load Balancer 모듈

SCP L4(NLB) 또는 L7(ALB) 로드 밸런서, 서버 그룹, 리스너, 멤버를 생성합니다.
SCP Provider의 race condition을 방지하기 위해 LB 생성 후 자동 대기(`time_sleep`)가 포함되어 있습니다.

---

## 생성 리소스

| SCP 리소스 | 설명 |
|-----------|------|
| `samsungcloudplatformv2_loadbalancer_loadbalancer` | 로드 밸런서 본체 |
| `time_sleep.wait_for_lb_active` | LB CREATING → ACTIVE 대기 (90초) |
| `samsungcloudplatformv2_loadbalancer_lb_server_group` | 백엔드 서버 그룹 |
| `time_sleep.wait_for_server_group_active` | 서버 그룹 등록 후 대기 (60초) |
| `samsungcloudplatformv2_loadbalancer_lb_listener` | LB 리스너 (수신 포트/프로토콜) |
| `samsungcloudplatformv2_loadbalancer_lb_member` (for_each) | 서버 그룹 멤버 |

---

## 입력 변수

### LB 기본 설정

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `lb_name` | `string` | — | 필수 | 로드 밸런서 이름 |
| `lb_layer` | `string` | `"L4"` | 선택 | LB 레이어 타입 (`L4`: TCP/UDP, `L7`: HTTP/HTTPS) |
| `lb_algorithm` | `string` | `"ROUND_ROBIN"` | 선택 | 분산 알고리즘 |
| `vpc_id` | `string` | — | 필수 | VPC ID |
| `subnet_id` | `string` | — | 필수 | LB frontend 서브넷 ID |
| `environment` | `string` | — | 필수 | 배포 환경 |

**lb_algorithm 허용값**: `ROUND_ROBIN`, `LEAST_CONNECTION`, `IP_HASH`, `WEIGHTED_ROUND_ROBIN`, `WEIGHTED_LEAST_CONNECTION`

### 서버 그룹 설정

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `server_group_name` | `string` | — | 필수 | 서버 그룹 이름 |
| `server_group_protocol` | `string` | `"HTTP"` | 선택 | 서버 그룹 프로토콜 (`HTTP`, `HTTPS`, `TCP`) |
| `server_group_subnet_id` | `string` | `""` | 선택 | 백엔드 노드 서브넷 ID (미설정 시 `subnet_id` 사용) |

### LB 서비스 설정

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `lb_service_port` | `number` | `443` | 선택 | LB 수신 포트 |
| `lb_service_protocol` | `string` | `"HTTPS"` | 선택 | LB 서비스 프로토콜 (`HTTP`, `HTTPS`, `TCP`) |
| `lb_session_duration_time` | `number` | `360` | 선택 | 세션 유지 시간 (초, L4 필수) |

### 서버 그룹 멤버

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `server_members` | `list(object)` | `[]` | 선택 | LB 서버 그룹에 등록할 멤버 목록 |
| `tags` | `map(string)` | `{}` | 선택 | 공통 태그 |

### server_members 객체 스키마

```hcl
object({
  server_id  = string           # SCP VM 인스턴스 ID
  ip_address = string           # VM 프라이빗 IP
  port       = number           # 백엔드 수신 포트
  weight     = optional(number, 1)  # 트래픽 가중치 (WEIGHTED 알고리즘용)
})
```

---

## 출력 값

| 출력명 | 타입 | 설명 |
|--------|------|------|
| `lb_id` | `string` | 로드 밸런서 ID |
| `lb_ip` | `null` | LB 서비스 IP (SCP Provider 미지원 — 콘솔에서 확인 필요) |
| `server_group_id` | `string` | 서버 그룹 ID |
| `lb_service_id` | `string` | LB 리스너 ID |
| `lb_name` | `string` | 로드 밸런서 이름 |

---

## 사용 예시

### Squid 내부 LB (L4 TCP)

```hcl
module "load_balancer_squid" {
  source = "../modules/load-balancer"

  lb_name     = "dev-squid-lb"
  vpc_id      = module.vpc.vpc_id
  subnet_id   = local.proxy_subnet_id  # 프록시 서브넷 (내부 LB)
  environment = "dev"

  server_group_name     = "dev-squid-server-group"
  server_group_protocol = "TCP"
  lb_service_port       = 43128
  lb_service_protocol   = "TCP"
  lb_layer              = "L4"

  server_members = [
    {
      server_id  = module.squid_proxy.vm_id
      ip_address = module.squid_proxy.private_ip
      port       = 43128
      weight     = 1
    }
  ]

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }

  depends_on = [module.vpc, module.squid_proxy]
}
```

### 사용자 대면 LB (L4 HTTPS)

```hcl
module "load_balancer_user" {
  source = "../modules/load-balancer"

  lb_name     = "dev-user-lb"
  vpc_id      = module.vpc.vpc_id
  subnet_id   = module.vpc.public_subnet_ids[0]  # 퍼블릭 서브넷 (외부 LB)
  environment = "dev"

  server_group_name     = "dev-user-server-group"
  server_group_protocol = "TCP"
  lb_service_port       = 443
  lb_service_protocol   = "TCP"

  # K8s 노드들은 배포 후 콘솔에서 수동 등록 권장
  server_members = []

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }
}
```

### LB 공인 IP 확인 후 방화벽 규칙 추가 (2단계 apply)

```bash
# 1단계: LB 생성
tofu apply -var-file=dev.tfvars -target=module.load_balancer_user

# SCP 콘솔에서 LB 공인 IP 확인 후 dev.tfvars에 입력
# user_lb_ip = "203.0.113.100"

# 2단계: IGW 방화벽 규칙 생성
tofu apply -var-file=dev.tfvars
```

---

## 주의사항 및 제약사항

- **race condition 대기**: SCP Provider는 LB 생성 직후 서버 그룹/리스너를 생성하면 CREATING 상태 충돌로 ERROR가 발생합니다. `time_sleep` 리소스로 90초(LB), 60초(서버 그룹) 대기가 자동 적용됩니다.
- **lb_ip 출력값**: SCP Provider v3.1.7은 LB 서비스 IP를 반환하지 않습니다. 실제 IP는 SCP 콘솔에서 확인하세요.
- **User LB**: SCP LB API v1.2 deprecated 이슈로 `enable_user_lb = false`(기본값)로 콘솔 수동 생성을 권장합니다.
- **HTTP 단독 사용 금지**: `lb_service_protocol = "HTTP"`만 사용하는 것은 보안상 권장하지 않습니다. HTTPS 또는 TCP를 사용하세요.
- **server_group_subnet_id**: 백엔드 노드가 LB와 다른 서브넷에 있는 경우(일반적) 이 변수에 백엔드 서브넷 ID를 지정하세요.
