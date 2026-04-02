# Squid Proxy 모듈

SCP 퍼블릭 서브넷에 Squid 포워드 프록시 서버를 생성합니다.
Air-gap 환경에서 VPC 내부 리소스(K8s 노드, DB VM 등)가 허용된 외부 목적지에만 접근할 수 있도록 Egress 트래픽을 제어합니다.

Ubuntu 24.04 이미지에 `user_data`(cloud-init)로 Squid를 자동 설치하며, `allowed_domains`와 `allowed_ips`를 기반으로 ACL을 자동 생성합니다.

---

## 트래픽 흐름

```
K8s 노드 / DB VM
      │
      ▼ (포트 43128)
Squid LB (내부 NLB, proxy 서브넷)
      │
      ▼ (포트 43128)
Squid Proxy VM (퍼블릭 서브넷)
      │
      ▼ ACL 검사 (도메인 화이트리스트 / IP 화이트리스트)
Internet Gateway → 허용된 외부 서비스
```

---

## 생성 리소스

| SCP 리소스 | 설명 |
|-----------|------|
| `samsungcloudplatformv2_security_group_security_group` | Squid VM 보안 그룹 |
| `samsungcloudplatformv2_security_group_security_group_rule` (proxy_ingress) | 허용된 CIDR에서 포트 43128 인바운드 |
| `samsungcloudplatformv2_security_group_security_group_rule` (ssh_ingress) | 관리자 CIDR에서 SSH 인바운드 |
| `samsungcloudplatformv2_security_group_security_group_rule` (egress_ip) | 아웃바운드 규칙 (IP/CIDR 명시, for_each) |
| `samsungcloudplatformv2_vpc_publicip` | Squid VM 공인 IP (IGW 타입) |
| `samsungcloudplatformv2_virtualserver_server` | Squid Proxy VM |

---

## 입력 변수

### VM 설정

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `environment` | `string` | — | 필수 | 배포 환경 (`dev`, `staging`, `prod`) |
| `public_subnet_id` | `string` | — | 필수 | Squid VM을 배치할 퍼블릭 서브넷 ID |
| `keypair_name` | `string` | — | 필수 | Squid VM SSH 키페어 이름 |
| `ubuntu_image_id` | `string` | — | 필수 | Ubuntu 24.04 이미지 ID |
| `squid_spec` | `string` | `"s1.large"` | 선택 | VM 서버 타입 (`s1v{cpu}m{mem}` 형식) |
| `squid_port` | `number` | `43128` | 선택 | Squid 수신 포트 |

### 네트워크 설정

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `vpc_cidr` | `string` | `"10.0.0.0/16"` | 선택 | Squid ACL 로컬 네트워크 CIDR |
| `admin_cidr` | `list(string)` | `[]` | 선택 | SSH 관리자 CIDR 목록 |
| `allowed_cidrs` | `list(string)` | `[]` | 선택 | 포트 43128 인바운드 허용 CIDR 목록 (Squid LB 서브넷 등) |

### Egress 제어

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `egress_ip_rules` | `list(object)` | `[]` | 선택 | VM SG 아웃바운드 규칙 (IP/CIDR 명시 필수) |
| `allowed_domains` | `list(string)` | 기본 도메인 목록 | 선택 | Squid ACL 허용 도메인 화이트리스트 |
| `allowed_ips` | `list(string)` | `[]` | 선택 | Squid ACL IP 직접 허용 목록 |
| `tags` | `map(string)` | `{}` | 선택 | 공통 태그 |

### egress_ip_rules 객체 스키마

```hcl
object({
  port_min    = number  # 시작 포트
  port_max    = number  # 종료 포트
  protocol    = string  # TCP, UDP
  cidr        = string  # 대상 CIDR (0.0.0.0/0 금지)
  description = string  # 규칙 설명
})
```

### 기본 허용 도메인 (allowed_domains 기본값)

- GitHub (`github.com`, `*.github.com`, `ghcr.io`)
- Docker Hub (`*.docker.io`, `*.docker.com`)
- Kubernetes (`registry.k8s.io`, `*.k8s.io`)
- Helm (`*.helm.sh`)
- Python/Node.js 패키지 (`pypi.org`, `registry.npmjs.org`)
- SCP API (`*service.example-cloud.com`)
- Ubuntu 패키지 (`archive.ubuntu.com`, `security.ubuntu.com`)
- OpenTofu/Terraform (`releases.hashicorp.com`, `registry.terraform.io`)
- cert-manager (`acme-v02.api.letsencrypt.org`)

---

## 출력 값

| 출력명 | 타입 | 설명 |
|--------|------|------|
| `vm_id` | `string` | Squid VM 인스턴스 ID |
| `private_ip` | `string` | Squid VM 프라이빗 IP (LB 멤버 등록용) |
| `security_group_id` | `string` | Squid VM 보안 그룹 ID |
| `public_ip_id` | `string` | Squid 공인 IP 리소스 ID |
| `public_ip_address` | `string` | Squid 공인 IP 주소 (IGW 방화벽 egress 소스 등록용) |

---

## 사용 예시

```hcl
module "squid_proxy" {
  source = "../modules/squid-proxy"

  environment      = "dev"
  public_subnet_id = module.vpc.public_subnet_ids[0]
  keypair_name     = module.keypair_squid.name
  ubuntu_image_id  = var.ubuntu_image_id
  squid_spec       = "s1v2m4"
  admin_cidr       = var.admin_cidr
  vpc_cidr         = var.vpc_cidr

  # Squid LB 서브넷에서만 43128 포트 인바운드 허용
  allowed_cidrs = ["10.0.30.0/24"]

  # SG 아웃바운드: SCP 정책상 0.0.0.0/0 금지 — IP/CIDR 명시 필수
  egress_ip_rules = [
    {
      port_min    = 80
      port_max    = 80
      protocol    = "TCP"
      cidr        = "0.0.0.0/0"  # 실제 사용 시 구체적 CIDR로 교체
      description = "HTTP 외부 접속"
    },
    {
      port_min    = 443
      port_max    = 443
      protocol    = "TCP"
      cidr        = "0.0.0.0/0"  # 실제 사용 시 구체적 CIDR로 교체
      description = "HTTPS 외부 접속"
    },
    {
      port_min    = 53
      port_max    = 53
      protocol    = "UDP"
      cidr        = "0.0.0.0/0"
      description = "DNS 조회"
    }
  ]

  # 추가 허용 도메인
  allowed_domains = concat(
    # 기본값에 추가 도메인 병합 가능
    [".service.example.internal"]
  )

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }

  depends_on = [module.vpc]
}
```

### 클라이언트 설정 (K8s 노드, Bastion VM)

```bash
# 환경변수로 프록시 설정 (Squid LB IP 사용)
export HTTP_PROXY=http://<squid_lb_ip>:43128
export HTTPS_PROXY=http://<squid_lb_ip>:43128
export NO_PROXY=localhost,127.0.0.1,10.0.0.0/8,service.example.internal

# containerd 프록시 설정 (K8s 노드)
cat > /etc/systemd/system/containerd.service.d/http-proxy.conf << EOF
[Service]
Environment="HTTP_PROXY=http://<squid_lb_ip>:43128"
Environment="HTTPS_PROXY=http://<squid_lb_ip>:43128"
Environment="NO_PROXY=localhost,10.0.0.0/8,service.example.internal"
EOF
systemctl daemon-reload && systemctl restart containerd
```

---

## 주의사항 및 제약사항

- **0.0.0.0/0 금지**: SCP 보안 정책상 보안 그룹 아웃바운드 규칙에 `0.0.0.0/0`을 사용할 수 없습니다. `egress_ip_rules`에 허용할 목적지 IP/CIDR을 명시하세요. 실제 운영 환경에서는 구체적인 CIDR 범위를 지정해야 합니다.
- **IGW 아웃바운드 규칙**: AWS IP 대역, 링크로컬(`169.254.x.x`), UDP 53 등은 SCP IGW 방화벽에서 거부됩니다. IGW 아웃바운드 규칙 대신 Squid ACL(`allowed_domains`, `allowed_ips`)로 대체하여 관리합니다.
- **ubuntu_image_id**: SCP 플랫폼 이미지 ID를 지정해야 합니다. 이미지 ID 조회 방법은 [이미지 ID 가이드](../../docs/guides/image-id-guide.md)를 참조하세요.
- **allowed_domains vs allowed_ips**: 도메인 기반 필터링(`allowed_domains`)은 DNS 해석이 필요합니다. IP가 고정된 서비스(CTEM, Infobank 등)는 `allowed_ips`로 직접 허용하는 것이 안정적입니다.
- **포트 43128**: SCP 정책상 표준 포트(3128) 대신 43128을 사용합니다.
- **부팅 디스크**: 16GB SSD로 고정되어 있습니다 (SCP 최솟값 기준).
