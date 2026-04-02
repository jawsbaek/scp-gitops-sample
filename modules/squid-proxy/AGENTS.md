<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# squid-proxy/

## Purpose

SCP 보안 정책상 아웃바운드 인터넷 접근이 제한되므로,
Squid 포워드 프록시 서버를 퍼블릭 서브넷에 배치하여
VPC 내부 리소스의 외부 통신을 제어하고 통로 역할을 합니다.

## Key Files

| File | Description |
|------|-------------|
| `main.tf` | Squid SG, SG 규칙(CIDR별 프록시 포트 허용), Squid VM 생성 |
| `variables.tf` | allowed_cidrs (다중 CIDR), squid_port, vm_spec, keypair_name 등 |
| `outputs.tf` | Squid VM ID, Private IP 출력 |

## Subdirectories

N/A

## For AI Agents

### Working In This Directory

- **SG 규칙**: `for_each = toset(var.allowed_cidrs)`로 CIDR별 프록시 포트(기본 43128) 인바운드 허용
- **프록시 포트**: Squid 기본 포트 3128 또는 커스텀 포트 (권장: 43128)
- **VM 스펙**: `s1v{cpu}m{mem}` 형식 (예: `s1v2m4`)
- **아웃바운드**: 모든 트래픽 허용 (외부 인터넷 통신용)
- **고정 IP**: 프록시 전용 NAT GW로 아웃바운드 IP 고정화

### Common Patterns

```hcl
# 프록시 접근 CIDR (SKE 노드 서브넷)
variable "allowed_cidrs" {
  description = "Squid 프록시 포트 접근 허용 CIDR 목록"
  type        = list(string)
  default     = ["10.0.10.0/24", "10.0.11.0/24"]  # SKE 노드 서브넷
}

# Squid 포트
variable "squid_port" {
  description = "Squid 포워드 프록시 포트"
  type        = number
  default     = 43128
}

# VM 스펙
variable "squid_spec" {
  description = "Squid VM 서버 스펙"
  type        = string
  default     = "s1v2m4"  # 2vCPU, 4GB RAM
}
```

## Dependencies

### Internal
- `../vpc` (퍼블릭 서브넷, VPC ID)
- `../keypair` (SSH 키페어)

### External
- **Provider**: `samsungcloudplatformv2` v3.1.7
- **NAT GW**: vpc 모듈의 프록시 전용 NAT GW (아웃바운드 IP 고정화)

## 설정 및 운영

### Squid 기본 설정

```bash
# Squid 설정 파일 (SSH 접근 후)
ssh -i ~/.ssh/<keypair>.pem ubuntu@<squid-private-ip>

# Squid 재시작
sudo systemctl restart squid

# 로그 확인
sudo tail -f /var/log/squid/access.log
```

### 클라이언트 프록시 설정

```bash
# 환경변수로 프록시 설정 (SKE 노드 또는 Bastion)
export http_proxy=http://<squid-private-ip>:43128
export https_proxy=http://<squid-private-ip>:43128

# apt, pip, curl 등이 자동으로 프록시 사용
apt update
pip install package
curl https://example.com
```

## Security Notes

- **접근 제어**: allowed_cidrs로 신뢰할 수 있는 CIDR만 허용
- **인증**: BASIC 인증 또는 IP 기반 접근 제어 (구성 선택)
- **로깅**: 프록시 트래픽 감시 목적 로그 활성화
- **캐싱**: 대역폭 절약 목적 캐시 정책 설정
- **필터링**: 차단할 URL 또는 도메인 정책 (선택적)

## 네트워크 흐름

```
[SKE Pod/VM] 
    ↓ (http_proxy=squid-ip:43128)
[Squid Proxy VM] 
    ↓ (NAT GW 아웃바운드)
[외부 인터넷]
```

## 주요 Squid 설정

| 항목 | 설명 |
|-----|------|
| 포트 | 43128 (기본값 3128) |
| 캐시 | ON (메모리 100MB + 디스크 1GB) |
| ACL | 접근 CIDR별 allow/deny |
| 로그 레벨 | ALL (개발/테스트), IMPORTANT (운영) |

## 모니터링

```bash
# Squid 프로세스 상태
sudo systemctl status squid

# 메모리/CPU 사용량
ps aux | grep squid

# 동시 접속 수
sudo ss -tpn | grep squid
```
