<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# load-balancer/

## Purpose

로드 밸런서(L4/L7), 백엔드 서버 그룹, 리스너, 멤버를 생성합니다.
SKE 클러스터 또는 VM 기반 서비스에 대한 트래픽 분산을 담당하며,
헬스 체크와 sticky session 설정을 지원합니다.

## Key Files

| File | Description |
|------|-------------|
| `main.tf` | LB 리소스, 서버 그룹, 리스너, 멤버, 헬스 체크 정의. time_sleep으로 LB ACTIVE 대기 |
| `variables.tf` | lb_name, lb_layer (L4/L7), 리스너 설정, 백엔드 멤버 등 |
| `outputs.tf` | LB ID, VIP(가상 IP), 리스너 포트 출력 |

## Subdirectories

N/A

## For AI Agents

### Working In This Directory

- **LB 생성**: `samsungcloudplatformv2_loadbalancer_loadbalancer`
- **ACTIVE 상태 대기**: `time_sleep` 90초로 LB 생성 완료 대기 (SCP API race condition 방지)
- **계층 타입**: `L4` (TCP/UDP) 또는 `L7` (HTTP/HTTPS)
- **헬스 체크**: 백엔드 멤버 응답성 확인 (interval, timeout, healthy/unhealthy threshold)
- **Sticky Session**: 세션 유지 정책 (선택적)

### Common Patterns

```hcl
# LB 리소너 설정 (L4 기반)
resource "samsungcloudplatformv2_loadbalancer_listener" "http" {
  lb_id           = samsungcloudplatformv2_loadbalancer_loadbalancer.main.id
  protocol        = "HTTP"
  port            = 80
  server_group_id = samsungcloudplatformv2_loadbalancer_lb_server_group.main.id
}

# 헬스 체크 (HTTP GET)
health_check_protocol = "HTTP"
health_check_port     = 8080
health_check_url_path = "/health"

# 멤버 추가 (VM IP)
for_each = toset(var.backend_members)
vm_ip = each.value
port  = 8080
```

## Dependencies

### Internal
- `../vpc` (서브넷, VPC ID 참조)

### External
- **Provider**: `samsungcloudplatformv2` v3.1.7
- **백엔드 멤버**: SKE 노드 IP 또는 VM 내부 IP

## Important Implementation Details

- **time_sleep 90초 대기**: LB 생성 후 즉시 서버 그룹/리스너 생성 시 race condition 발생 → ERROR 상태 전환. 반드시 90초 대기.
- **프로토콜 변환**: L7에서 http→https redirect 지원 (선택적)
- **세션 지속성**: source_ip 기반 sticky session으로 클라이언트를 동일 백엔드로 라우팅

## Security Notes

- **백엔드 SG**: 로드 밸런서 서브넷에서 백엔드 포트 인바운드 허용 필수
- **헬스 체크 응답**: 백엔드는 헬스 체크 요청(HTTP GET 등)에 200 응답 필수
- **HTTPS**: TLS 인증서 설정 시 cert-manager 모듈 참조
- **DDoS 보호**: SCP LB는 기본 DDoS 방어 포함 (설정 불필요)

## 일반적인 구성

| 시나리오 | 설정 |
|---------|------|
| SKE 인그레스 | L7 HTTP/HTTPS, 리스너 80/443, 멤버는 노드 풀의 노드 IP |
| 웹 서비스 | L7 HTTP, 포트 80, sticky session enabled |
| API 서버 | L4 TCP, 포트 8080, 헬스 체크 TCP 또는 HTTP GET |
