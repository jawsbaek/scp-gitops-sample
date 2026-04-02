<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# vpc/

## Purpose

VPC, 서브넷, 인터넷 게이트웨이, NAT 게이트웨이 등 네트워크 기본 인프라를 생성합니다.
모든 환경(dev/staging/prod)의 네트워크 기초를 담당하며, 높은 가용성을 위해 다중 AZ를 지원합니다.

## Key Files

| File | Description |
|------|-------------|
| `main.tf` | VPC, 퍼블릭/프라이빗 서브넷, IGW, NAT GW, 프록시 전용 NAT GW 정의 |
| `variables.tf` | vpc_cidr, 서브넷 설정, 게이트웨이 활성화 플래그 등 |
| `outputs.tf` | VPC ID, 서브넷 ID 목록, NAT GW IP 등 출력 |

## Subdirectories

N/A

## For AI Agents

### Working In This Directory

- **리소스 생성**: `samsungcloudplatformv2_vpc_vpc`, `samsungcloudplatformv2_vpc_subnet`, `samsungcloudplatformv2_vpc_internet_gateway`, `samsungcloudplatformv2_vpc_nat_gateway`
- **삭제 방지**: 모든 리소스에 `lifecycle { prevent_destroy = true }` 적용 — prod 환경 네트워크 무결성 보호
- **서브넷 타입**: 반드시 `"GENERAL"` 사용. `"PUBLIC"`, `"PRIVATE"` 금지
- **IGW 타입**: `"IGW"` 사용 (GGW, SIGW는 특수 용도)
- **Logging**: `firewall_loggable = false` (로깅 스토리지 미연결 시 필수)
- **다중 AZ 지원**: `availability_zone` 파라미터로 서브넷을 각 AZ에 배치

### Common Patterns

```hcl
# 서브넷 설정 (환경별 tfvars에서)
public_subnets = [
  {
    name              = "kr-west1a-public"
    cidr              = "10.0.1.0/24"
    availability_zone = "kr-west1a"
  }
]

# CIDR 검증 (variables.tf)
variable "vpc_cidr" {
  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "유효한 IPv4 CIDR 형식이어야 합니다 (예: 10.0.0.0/16)."
  }
}
```

## Dependencies

### Internal
- 자체 모듈 (다른 모듈에 의존하지 않음)
- 상위 모듈(environment/)에서 호출됨

### External
- **Provider**: `samsungcloudplatformv2` v3.1.7
- **Region**: `kr-west1`, `kr-east1` 만 허용

## Security Notes

- VPC 삭제 시 모든 하위 리소스(서브넷, SKE, NAT 등) 영향 → `prevent_destroy = true` 필수
- 프라이빗 서브넷 통신: NAT GW 필수
- 프록시 전용 NAT GW: Squid 아웃바운드 IP 고정화
- IGW 방화벽: 신뢰할 수 있는 CIDR만 허용 (environment 모듈의 firewall_rules 참조)
