<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# bastion/

## Purpose

관리용 점프 서버(Bastion Host)를 퍼블릭 서브넷에 생성합니다.
용도(bastion_type: k8s-mgr, db)에 따라 전용 보안 그룹과 VM을 배치하며,
관리자 CIDR에서의 SSH 접근만 허용합니다.

## Key Files

| File | Description |
|------|-------------|
| `main.tf` | Bastion SG, SG 규칙(CIDR별 SSH 허용), VM 리소스 정의 |
| `variables.tf` | bastion_type, admin_cidr (다중 CIDR 지원), vm_spec, keypair_name 등 |
| `outputs.tf` | Bastion VM ID, Public IP 출력 |

## Subdirectories

N/A

## For AI Agents

### Working In This Directory

- **SG 규칙**: `for_each = toset(var.admin_cidr)`로 CIDR별 개별 SSH 규칙 생성
- **Bastion 타입**: `k8s-mgr` (Kubernetes 관리용) 또는 `db` (DB 관리용) — 태그로 구분
- **VM 스펙**: `s1v{cpu}m{mem}` 형식 사용 (예: `s1v2m4`)
- **이미지 선택**: SCP 콘솔에서 공식 이미지 ID 확인 필수
- **키페어**: 별도 keypair 모듈에서 생성된 키페어 이름 참조

### Common Patterns

```hcl
# admin_cidr 다중 지원
variable "admin_cidr" {
  description = "관리자 CIDR 목록 (예: [\"203.0.113.0/24\", \"198.51.100.0/24\"])"
  type        = list(string)
}

# SG 규칙 생성
for_each = toset(var.admin_cidr)
remote_ip_prefix = each.value  # 각 CIDR별 개별 규칙

# 환경별 설정 (dev.tfvars 예시)
bastion_type   = "k8s-mgr"
admin_cidr     = ["203.0.113.0/24"]
bastion_spec   = "s1v2m4"
```

## Dependencies

### Internal
- `../security` (보안 그룹 리소스로 직접 정의하지만, 패턴은 security 모듈 참조)
- `../keypair` (keypair_name으로 참조)

### External
- **Provider**: `samsungcloudplatformv2` v3.1.7
- **서브넷**: 퍼블릭 서브넷 ID (environment 모듈에서 전달)
- **VPC**: VPC ID (environment 모듈에서 전달)

## Security Notes

- **최소 권한**: SSH(포트 22)만 허용, 다른 인바운드 트래픽 차단
- **관리자 CIDR**: 반드시 조직 네트워크 범위로 제한
- **아웃바운드**: 모든 트래픽 허용 (SKE 클러스터, DB 접근용)
- **K8s 관리용**: kubeconfig로 SKE 클러스터 접근
- **DB 관리용**: psql, mysql 클라이언트로 DB 접근
