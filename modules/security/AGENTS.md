<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# security/

## Purpose

보안 그룹(Security Group) 및 규칙을 생성합니다.
CIDR 기반 또는 SG 기반 인바운드/아웃바운드 트래픽 제어를 지원하며, 다중 CIDR에 대한 for_each 패턴을 제공합니다.

## Key Files

| File | Description |
|------|-------------|
| `main.tf` | SG 생성, ingress_rules_flat/egress_rules_flat for_each 패턴 (다중 CIDR 지원) |
| `variables.tf` | sg_name, ingress_rules, egress_rules, loggable, environment 등 |
| `outputs.tf` | 보안 그룹 ID 출력 |

## Subdirectories

N/A

## For AI Agents

### Working In This Directory

- **SG 생성**: `samsungcloudplatformv2_security_group_security_group`
- **규칙 생성**: `samsungcloudplatformv2_security_group_security_group_rule` (단일 프로토콜/포트/CIDR 당 1개 규칙)
- **for_each 패턴**: ingress/egress 규칙 내 cidr_blocks 배열을 flatten하여 CIDR별 개별 규칙 생성
- **프로토콜**: `null` (모든 프로토콜), `"tcp"`, `"udp"`, `"icmp"` 만 사용. `"ALL"` 금지
- **Logging**: 로깅 스토리지 미연결 시 `loggable = false`

### Common Patterns

```hcl
# 규칙 정의 (환경별)
ingress_rules = [
  {
    protocol      = "tcp"
    from_port     = 443
    to_port       = 443
    description   = "HTTPS 허용"
    cidr_blocks   = ["10.0.0.0/16"]  # 다중 CIDR 지원
    remote_group_id = null
  }
]

# for_each 예시 (main.tf)
for pair in flatten([
  for i, rule in var.ingress_rules :
  length(rule.cidr_blocks) > 0 ?
  [for j, cidr in rule.cidr_blocks : { ... }] :
  [{ remote_group_id = rule.remote_group_id, ... }]
])
```

## Dependencies

### Internal
- VPC 모듈 (subnet/VPC ID 필요 시)

### External
- **Provider**: `samsungcloudplatformv2` v3.1.7
- **SCP API 제약**: 프로토콜 값 정확성 필수 (자세히는 docs/provisioning-issues.md 참조)

## Security Notes

- **최소 권한 원칙**: 필요한 프로토콜/포트/CIDR만 명시
- **SG 간 참조**: remote_group_id로 SG 간 통신 제어 가능
- **아웃바운드**: 기본적으로 모든 트래픽 허용 (필요 시 제한)
- **로깅**: prod 환경 중요 SG는 로깅 스토리지 설정 후 `loggable = true`
