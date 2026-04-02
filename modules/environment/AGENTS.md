<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# environment/

## Purpose

환경(dev/staging/prod) 전체 인프라를 오케스트레이션하는 루트 모듈입니다.
VPC, SKE 클러스터, Bastion, Database, IAM, Load Balancer, Object Storage 등 모든 자식 모듈을 호출하고,
외부 IP 화이트리스트 관리(locals_cidr.tf)를 담당합니다.

## Key Files

| File | Description |
|------|-------------|
| `main.tf` | VPC, security, ske-cluster, bastion, database, iam, load-balancer, object-storage, keypair 모듈 호출 |
| `variables.tf` | 모든 자식 모듈 변수 집계 |
| `outputs.tf` | SKE kubeconfig, VPC ID, LB IP 등 최상위 출력 |
| `locals_cidr.tf` | 외부 서비스 IP 화이트리스트 (Squid 설정, IGW 방화벽 규칙 등) |

## Subdirectories

N/A

## For AI Agents

### Working In This Directory

- **이름 기반 서브넷 룩업**: `subnet_ids_by_name` locals로 인덱스 대신 이름 사용 → 서브넷 순서 변경 안전
- **멀티 AZ 노드**: `node_subnet_ids` locals로 단일/멀티 AZ 서브넷 리스트 자동 구성
- **외부 IP 관리**: `locals_cidr.tf`에서 Squid IP, admin CIDR, user CIDR 정의
- **firewall_rules**: user_lb_ip와 user_access_cidr 조합으로 IGW 방화벽 규칙 자동 생성
- **K8s 서브넷**: k8s_subnet_name, k8s_node_subnet_names (멀티 AZ), db_subnet_name, proxy_subnet_name 정확 지정

### Common Patterns

```hcl
# locals_cidr.tf에서 외부 IP 정의
locals {
  squid_egress_ip_rules = [...]    # Squid 아웃바운드 IP + 포트
  squid_allowed_ips     = [...]    # Squid 프록시 접근 IP
}

# main.tf에서 VPC 호출
module "vpc" {
  source            = "../vpc"
  vpc_name          = var.vpc_name
  vpc_cidr          = var.vpc_cidr
  public_subnets   = var.public_subnets
  private_subnets  = var.private_subnets
  environment       = var.environment
}

# 서브넷 ID 이름 기반 룩업
locals {
  subnet_ids_by_name = {
    for idx, s in var.private_subnets : s.name => module.vpc.private_subnet_ids[idx]
  }
  k8s_subnet_id = local.subnet_ids_by_name[var.k8s_subnet_name]
}
```

## Dependencies

### Internal
- `../vpc`
- `../security`
- `../ske-cluster`
- `../bastion`
- `../database`
- `../iam`
- `../load-balancer`
- `../object-storage`
- `../keypair`

### External
- **Provider**: `samsungcloudplatformv2` v3.1.7
- **Data sources**: SCP 콘솔에서 확인 가능한 이미지 ID, 서버 타입 등

## Important Notes

- **환경별 tfvars**: `environments/{dev,staging,prod}.tfvars`에서 변수 주입
- **K8s 버전**: `v` 접두어 필수 (예: `v1.32.8`) — SCP 콘솔에서 지원 버전 확인
- **서버 타입**: `s1v{cpu}m{mem}` 형식만 허용 (예: `s1v2m4`)
- **외부 IP 화이트리스트**: locals_cidr.tf에서 정의한 IP가 IGW 방화벽, Bastion SG, Squid SG에 전파됨
- **prod 리소스**: critical 리소스(VPC, SKE, DB)에 `prevent_destroy = true` 필수
