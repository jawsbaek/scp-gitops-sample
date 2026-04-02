# SCP GitOps 네트워크 아키텍처 상세 문서

> Samsung Cloud Platform(SCP) 기반 GitOps 인프라의 네트워크 설계 및 운영 가이드

---

## 목차

1. [개요](#1-개요)
2. [서브넷 구조](#2-서브넷-구조)
3. [네트워크 다이어그램](#3-네트워크-다이어그램)
4. [보안 그룹 규칙](#4-보안-그룹-규칙)
5. [포트 레퍼런스](#5-포트-레퍼런스)
6. [운영 가이드](#6-운영-가이드)
7. [보안 고려사항](#7-보안-고려사항)
8. [네트워크 트러블슈팅](#8-네트워크-트러블슈팅)

---

## 1. 개요

### 설계 원칙

#### 1.1 최소 권한 원칙 (Principle of Least Privilege)

```
모든 통신은 필요한 최소한의 포트와 프로토콜만 허용합니다.

예시:
- ❌ 0.0.0.0/0에서 모든 포트 허용
- ✅ 특정 CIDR에서 특정 포트만 허용
```

각 보안 그룹(SG)은 다음 규칙을 준수합니다:
- **인바운드**: 명시적으로 필요한 트래픽만 허용
- **아웃바운드**: 기본 거부 원칙 적용 후 필요한 것만 개방

#### 1.2 Squid 프록시를 통한 통제된 출구 (Controlled Egress)

인터넷 아웃바운드 트래픽은 반드시 Squid 프록시를 경유하여:
- 모든 외부 통신 로깅
- 악성 도메인 차단
- 비인가 다운로드 방지
- 규정 준수 감사 가능

#### 1.3 역할별 서브넷 분리 (Role-Based Segregation)

```mermaid
graph TD
    subgraph VPC["VPC: 10.10.0.0/16 (SCP kr-west1)"]
        subgraph PUB["Public Subnet (10.10.1.0/24)"]
            B1["Bastion-DB — SSH 진입점"]
            B2["Bastion-WAS — SSH 진입점"]
            SQ["Squid VM — 프록시 서버"]
            ULB["User LB — 사용자 접근"]
        end
        subgraph K8S["Private K8s (10.10.10.0/24)"]
            SKE["SKE 워커 노드<br/>+ Istio Ingress"]
        end
        subgraph DB["Private DB (10.10.20.0/24)"]
            EPAS["EPAS (PostgreSQL 호환)"]
            REDIS["Redis (캐시/메시지 큐)"]
        end
        subgraph PROXY["Private Proxy (10.10.30.0/24)"]
            SLB["Squid 내부 로드밸런서"]
        end
    end
```

각 서브넷은 정확한 목적으로만 사용되며, 역할 간 통신은 명시적으로 제어됩니다.

---

## 2. 서브넷 구조

### 2.1 환경별 VPC/서브넷 구성

각 환경은 독립된 VPC와 서브넷을 사용합니다. Staging/Prod는 HA를 위한 멀티 AZ 구성이며, 보안 그룹 규칙은 수퍼넷 CIDR(`/23`)으로 두 AZ를 단일 규칙으로 커버합니다.

| 환경 | VPC CIDR | 용도 |
|------|----------|------|
| dev | 10.10.0.0/16 | 개발/실험 (단일 AZ) |
| staging | 10.20.0.0/16 | 통합 테스트 (멀티 AZ) |
| prod | 10.30.0.0/16 | 프로덕션 (멀티 AZ, HA) |

#### Dev 환경 서브넷 (10.10.0.0/16)

| 서브넷 이름 | CIDR | 타입 | 게이트웨이 | 배치 리소스 |
|-----------|------|------|-----------|-----------|
| dev-public-subnet | 10.10.1.0/24 | PUBLIC | IGW | Bastion-DB, Bastion-WAS, Squid VM, User LB |
| dev-private-k8s-subnet | 10.10.10.0/24 | PRIVATE | NAT | SKE K8s 워커 노드 |
| dev-private-db-subnet | 10.10.20.0/24 | PRIVATE | NAT | EPAS, Redis |
| dev-private-proxy-subnet | 10.10.30.0/24 | PRIVATE | NAT | Squid 내부 LB |

#### Staging 환경 서브넷 (10.20.0.0/16, 멀티 AZ)

| 서브넷 이름 | CIDR | AZ | 타입 | SG 규칙용 수퍼넷 |
|-----------|------|-----|------|----------------|
| stg-public-subnet-1 | 10.20.1.0/24 | kr-west1a | PUBLIC | 10.20.1.0/23 |
| stg-public-subnet-2 | 10.20.2.0/24 | kr-west1b | PUBLIC | ↑ |
| stg-private-k8s-subnet-1 | 10.20.10.0/24 | kr-west1a | PRIVATE | 10.20.10.0/23 |
| stg-private-k8s-subnet-2 | 10.20.11.0/24 | kr-west1b | PRIVATE | ↑ |
| stg-private-db-subnet-1 | 10.20.20.0/24 | kr-west1a | PRIVATE | 10.20.20.0/23 |
| stg-private-db-subnet-2 | 10.20.21.0/24 | kr-west1b | PRIVATE | ↑ |
| stg-private-proxy-subnet | 10.20.30.0/24 | kr-west1a | PRIVATE | 10.20.30.0/24 |

#### Prod 환경 서브넷 (10.30.0.0/16, 멀티 AZ + HA)

| 서브넷 이름 | CIDR | AZ | 타입 | SG 규칙용 수퍼넷 |
|-----------|------|-----|------|----------------|
| prd-public-subnet-1 | 10.30.1.0/24 | kr-west1a | PUBLIC | 10.30.1.0/23 |
| prd-public-subnet-2 | 10.30.2.0/24 | kr-west1b | PUBLIC | ↑ |
| prd-private-k8s-subnet-1 | 10.30.10.0/24 | kr-west1a | PRIVATE | 10.30.10.0/23 |
| prd-private-k8s-subnet-2 | 10.30.11.0/24 | kr-west1b | PRIVATE | ↑ |
| prd-private-db-subnet-1 | 10.30.20.0/24 | kr-west1a | PRIVATE | 10.30.20.0/23 |
| prd-private-db-subnet-2 | 10.30.21.0/24 | kr-west1b | PRIVATE | ↑ |
| prd-private-proxy-subnet | 10.30.30.0/24 | kr-west1a | PRIVATE | 10.30.30.0/24 |

> **수퍼넷 설계 원칙**: 멀티 AZ 환경에서 K8s, DB 서브넷은 각각 `/23` 수퍼넷으로 묶어 보안 그룹 규칙 수를 최소화합니다. 예를 들어 `10.20.10.0/23`은 kr-west1a(`10.20.10.0/24`)와 kr-west1b(`10.20.11.0/24`)를 모두 커버합니다.

### 2.2 VPC 및 서브넷 구성 (Dev 상세)

**VPC**: 10.10.0.0/16 (SCP kr-west1 리전)

| 서브넷 이름 | CIDR | 타입 | 게이트웨이 | 배치 리소스 | 노드 수 |
|-----------|------|------|-----------|-----------|--------|
| public-subnet | 10.10.1.0/24 | PUBLIC | IGW | Bastion-DB, Bastion-WAS, Squid VM, User LB | 최대 5 |
| private-k8s | 10.10.10.0/24 | PRIVATE | NAT | SKE K8s 워커 노드 (Istio Ingress 포함) | 3-10 |
| private-db | 10.10.20.0/24 | PRIVATE | NAT | EPAS(Primary), Redis(Primary) | 2-3 |
| private-proxy | 10.10.30.0/24 | PRIVATE | NAT | Squid 내부 로드밸런서 | 1-2 |

### 2.2 서브넷별 역할 상세 설명

#### Public Subnet (10.10.1.0/24)

**목적**: 인터넷과 접한 진입점, 관리 인터페이스 배치

**배치 리소스**:
- **Bastion-DB**: 데이터베이스 관리용 배스천 호스트 (SSH 22)
- **Bastion-WAS**: Kubernetes 클러스터 관리용 배스천 호스트 (SSH 22)
- **Squid VM**: 프록시 서버 (TCP 3128, SSH 22)
- **User LB**: 사용자 트래픽용 로드밸런서 (HTTP 80, HTTPS 443)

**특징**:
- 인터넷 게이트웨이(IGW)에 직접 연결
- 모든 리소스는 공인 IP 필요
- 운영자 CIDR(`admin_cidr`)에서만 SSH 접근 가능

#### Private K8s Subnet (10.10.10.0/24)

**목적**: SKE Kubernetes 노드 배치, 애플리케이션 실행 환경

**배치 리소스**:
- **SKE 워커 노드**: 3-10개 노드, Istio Ingress Controller 포함
- 모든 Pod 및 서비스

**특징**:
- 인터넷 접근은 NAT 게이트웨이를 통해서만 가능
- Private 도메인은 CoreDNS(10.10.10.x) 사용
- 클러스터 내부 통신: Pod-to-Pod, Node-to-Node 모두 허용

#### Private DB Subnet (10.10.20.0/24)

**목적**: 데이터베이스 및 캐시 계층 배치

**배치 리소스**:
- **EPAS Primary**: PostgreSQL 호환 데이터베이스 (TCP 5444)
- **Redis Primary**: 세션 캐시 및 메시지 큐 (TCP 6379)

**특징**:
- 외부 직접 접근 불가
- Bastion을 통한 SSH 터널만 가능
- 애플리케이션(K8s)에서만 직접 접근 허용

#### Private Proxy Subnet (10.10.30.0/24)

**목적**: Squid 프록시 내부 로드밸런서 배치

**배치 리소스**:
- **Squid 내부 LB**: 프록시 트래픽 로드 밸런싱 (TCP 3128)

**특징**:
- 모든 내부 VM이 이 LB로 프록시 요청 전달
- LB가 실제 Squid VM으로 트래픽 분배
- 외부 접근 불가

---

## 3. 네트워크 다이어그램

### 3.1 전체 네트워크 아키텍처

```mermaid
graph TD
    INET["🌐 인터넷 (0.0.0.0/0)"]
    FW["SCP Global Firewall<br/>DDoS 보호 + WAF (L7)"]
    INET --> FW

    FW -->|"HTTPS 443/HTTP 80<br/>user_access_cidr"| USERLB
    FW -->|"SSH 22<br/>admin_cidr"| BASTDB
    FW -->|"SSH 22<br/>admin_cidr"| BASTWAS

    subgraph PUBLIC["Public Subnet (10.10.1.0/24) — IGW 연결"]
        USERLB["User LB<br/>HTTP 80 / HTTPS 443"]
        BASTDB["Bastion-DB<br/>SSH :22"]
        BASTWAS["Bastion-WAS<br/>SSH :22"]
        SQUID["⚠️ Squid VM<br/>Proxy :3128<br/>유일한 외부 게이트웨이"]
    end

    USERLB -->|"NodePort 30000-32767"| K8S
    BASTDB -->|"TCP 5444 / 6379"| DB
    BASTWAS -->|"TCP 6443 / 443"| K8S
    BASTWAS -->|"SSH 22 (관리)"| SQUID

    subgraph PRIVATE["Private Subnets — NAT Gateway 보호"]
        subgraph K8S_NET["Private K8s (10.10.10.0/24)"]
            K8S["SKE Master + Worker Nodes (3-10)<br/>Istio Ingress Controller<br/>All Pods & Services"]
        end
        subgraph DB_NET["Private DB (10.10.20.0/24)"]
            DB["EPAS (PostgreSQL) :5444<br/>Redis :6379"]
        end
        subgraph PROXY_NET["Private Proxy (10.10.30.0/24)"]
            PROXYLB["Squid 내부 LB<br/>TCP :3128"]
        end
    end

    K8S -->|"TCP 5444 / 6379"| DB
    K8S -->|"TCP 3128"| PROXYLB
    DB -->|"TCP 3128"| PROXYLB
    PROXYLB -->|"TCP 3128"| SQUID
    SQUID -->|"HTTP 80 / HTTPS 443 / DNS 53<br/>도메인 화이트리스트"| INET
```

### 3.2 트래픽 흐름 시퀀스

#### 시나리오 1: 운영자가 데이터베이스 접근

```mermaid
sequenceDiagram
    participant ADMIN as 관리자 워크스테이션
    participant BAST as Bastion-DB (Public Subnet)
    participant DB as EPAS/Redis (Private DB Subnet)

    ADMIN->>BAST: SSH :22 (admin_cidr)
    BAST->>DB: SSH 터널 또는 TCP :5444 / :6379
    DB-->>BAST: DB 응답
    BAST-->>ADMIN: 터널 응답
```

**Terraform Code**:
```hcl
# 설정 사례
locals {
  admin_cidr = "203.0.113.0/24"  # 운영자 회사 IP
}

# Bastion-DB에 SSH 접근 허용
resource "scp_security_group" "bastion_db" {
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [local.admin_cidr]
  }

  # Bastion-DB에서 DB로 접근
  egress {
    from_port       = 5444
    to_port         = 5444
    protocol        = "tcp"
    security_groups = [scp_security_group.db.id]
  }
}
```

#### 시나리오 2: 사용자가 웹 서비스 접근

```mermaid
sequenceDiagram
    participant USER as 사용자 (user_access_cidr)
    participant LB as User LB (Public Subnet)
    participant ISTIO as Istio Ingress (Private K8s)
    participant POD as Application Pod

    USER->>LB: HTTPS :443 / HTTP :80
    LB->>ISTIO: NodePort :30000-32767
    ISTIO->>POD: Service Routing
    POD-->>ISTIO: 응답
    ISTIO-->>LB: 응답
    LB-->>USER: 응답
```

#### 시나리오 3: K8s 노드가 인터넷 아웃바운드 (예: 컨테이너 이미지 pull)

```mermaid
sequenceDiagram
    participant K8S as K8s Node (Private K8s Subnet)
    participant LB as Squid 내부 LB (Private Proxy)
    participant SQUID as Squid VM (Public Subnet)
    participant INET as 인터넷 (도메인 화이트리스트)

    K8S->>LB: HTTP/HTTPS 요청 → :3128
    LB->>SQUID: 프록시 요청 :3128
    SQUID->>INET: 실제 외부 요청 (허용 도메인만)
    INET-->>SQUID: 응답
    SQUID-->>LB: 응답
    LB-->>K8S: 응답
```

---

## 4. 보안 그룹 규칙

### 4.1 보안 그룹 매트릭스

| SG 이름 | 용도 | 인바운드 | 아웃바운드 |
|---------|------|---------|-----------|
| sg-bastion-db | DB 관리 호스트 | SSH 22 ← admin_cidr | SSH 22, TCP 5444, TCP 6379 → 10.10.20.0/24; TCP 3128 → Proxy LB |
| sg-bastion-was | K8s 관리 호스트 | SSH 22 ← admin_cidr | SSH 22, TCP 443, TCP 6443 → 10.10.10.0/24; SSH 22 → Squid VM; TCP 3128 → Proxy LB |
| sg-k8s-nodes | SKE 워커 노드 | ALL ← 10.10.10.0/24; TCP 6443, 443, 80, NodePort(30000-32767) ← 10.10.1.0/24 | TCP 5444, 6379 → 10.10.20.0/24; TCP 3128 → Proxy LB; ALL ← 10.10.10.0/24; UDP 53 → 10.10.0.0/16 |
| sg-db | 데이터베이스 (EPAS, Redis) | TCP 5444, 6379 ← 10.10.10.0/24 & 10.10.1.0/24 | TCP 3128 → Proxy LB |
| sg-squid-lb | Squid 내부 로드밸런서 | TCP 3128 ← 10.10.10.0/24, 10.10.20.0/24, 10.10.1.0/24 | TCP 3128 → 10.10.1.0/24 (Squid VM) |
| sg-squid-vm | Squid 프록시 서버 | TCP 3128 ← Proxy LB; SSH 22 ← Bastion-WAS | TCP 80, 443, UDP 53 → 0.0.0.0/0 (유일한 외부 게이트웨이) |
| sg-user-lb | 사용자 로드밸런서 | TCP 443, 80 ← user_access_cidr | TCP 80, 443, NodePort(30000-32767) → 10.10.10.0/24 |

### 4.2 각 SG 상세 규칙

> 실제 Terraform 구현은 [`modules/security/main.tf`](../modules/security/main.tf)를 참조하세요.

#### sg-bastion-db: 데이터베이스 배스천

| 방향 | 프로토콜 | 포트 | 소스/대상 | 용도 |
|------|---------|------|---------|------|
| inbound | TCP | 22 | `var.admin_cidr` | 운영자 SSH 접근 |
| outbound | TCP | 5444 | sg-db | EPAS 접근 |
| outbound | TCP | 6379 | sg-db | Redis 접근 |
| outbound | TCP | 3128 | `var.private_proxy_subnet` | Squid 프록시 |

#### sg-bastion-was: K8s 배스천

| 방향 | 프로토콜 | 포트 | 소스/대상 | 용도 |
|------|---------|------|---------|------|
| inbound | TCP | 22 | `var.admin_cidr` | 운영자 SSH 접근 |
| outbound | TCP | 6443 | sg-k8s-nodes | Kubernetes API |
| outbound | TCP | 443 | sg-k8s-nodes | Kubernetes HTTPS |
| outbound | TCP | 22 | sg-squid-vm | Squid VM 관리 SSH |
| outbound | TCP | 3128 | `var.private_proxy_subnet` | Squid 프록시 |

#### sg-k8s-nodes: SKE 노드 클러스터

| 방향 | 프로토콜 | 포트 | 소스/대상 | 용도 |
|------|---------|------|---------|------|
| inbound | ALL | ALL | self | 클러스터 내부 통신 |
| inbound | TCP | 443 | sg-user-lb | HTTPS from User LB |
| inbound | TCP | 80 | sg-user-lb | HTTP from User LB |
| inbound | TCP | 30000-32767 | sg-user-lb | NodePort 범위 |
| inbound | TCP | 6443 | sg-bastion-was | Kubernetes API |
| outbound | TCP | 5444 | sg-db | EPAS |
| outbound | TCP | 6379 | sg-db | Redis |
| outbound | TCP | 3128 | `var.private_proxy_subnet` | Squid 프록시 |
| outbound | UDP | 53 | `var.vpc_cidr`, 8.8.8.8/32 | DNS |

#### sg-db: 데이터베이스 (EPAS + Redis)

| 방향 | 프로토콜 | 포트 | 소스/대상 | 용도 |
|------|---------|------|---------|------|
| inbound | TCP | 5444 | sg-k8s-nodes | EPAS from K8s |
| inbound | TCP | 6379 | sg-k8s-nodes | Redis from K8s |
| inbound | TCP | 5444 | sg-bastion-db | EPAS from Bastion |
| inbound | TCP | 6379 | sg-bastion-db | Redis from Bastion |
| outbound | TCP | 3128 | `var.private_proxy_subnet` | Squid 프록시 |

#### sg-squid-lb: Squid 내부 로드밸런서

| 방향 | 프로토콜 | 포트 | 소스/대상 | 용도 |
|------|---------|------|---------|------|
| inbound | TCP | 3128 | K8s/DB/Public 서브넷 CIDR | 내부 프록시 요청 |
| outbound | TCP | 3128 | sg-squid-vm | Squid VM으로 전달 |

#### sg-squid-vm: Squid 프록시 서버

| 방향 | 프로토콜 | 포트 | 소스/대상 | 용도 |
|------|---------|------|---------|------|
| inbound | TCP | 3128 | sg-squid-lb | 프록시 트래픽 |
| inbound | TCP | 22 | sg-bastion-was | 관리 SSH |
| outbound | TCP | 80 | 0.0.0.0/0 | HTTP → 인터넷 (유일한 외부 게이트웨이) |
| outbound | TCP | 443 | 0.0.0.0/0 | HTTPS → 인터넷 |
| outbound | UDP | 53 | 0.0.0.0/0 | DNS → 인터넷 |

#### sg-user-lb: 사용자 로드밸런서

| 방향 | 프로토콜 | 포트 | 소스/대상 | 용도 |
|------|---------|------|---------|------|
| inbound | TCP | 443 | `var.user_access_cidr` | HTTPS from 사용자 |
| inbound | TCP | 80 | `var.user_access_cidr` | HTTP from 사용자 |
| outbound | TCP | 443 | sg-k8s-nodes | HTTPS → K8s |
| outbound | TCP | 80 | sg-k8s-nodes | HTTP → K8s |
| outbound | TCP | 30000-32767 | sg-k8s-nodes | NodePort 범위 |

---

## 5. 포트 레퍼런스

### 5.1 포트 용도 매트릭스

| 프로토콜 | 포트 | 용도 | 소스 → 대상 | SG |
|---------|------|------|-----------|-----|
| TCP | 22 | SSH 관리 | admin_cidr → Bastion | bastion-db, bastion-was |
| TCP | 80 | HTTP | user_access_cidr → User LB → K8s | user-lb, k8s-nodes |
| TCP | 443 | HTTPS | user_access_cidr → User LB → K8s | user-lb, k8s-nodes |
| TCP | 3128 | Squid 프록시 | 내부 VM → Proxy LB → Squid VM | squid-lb, squid-vm |
| TCP | 5444 | EPAS (PostgreSQL) | K8s, Bastion-DB → DB | k8s-nodes, bastion-db, db |
| TCP | 6379 | Redis | K8s, Bastion-DB → DB | k8s-nodes, bastion-db, db |
| TCP | 6443 | Kubernetes API | Bastion-WAS, K8s → K8s | bastion-was, k8s-nodes |
| TCP | 30000-32767 | NodePort 범위 | User LB, K8s 내부 → K8s | k8s-nodes |
| UDP | 53 | DNS | K8s, DB → 내부/8.8.8.8 | k8s-nodes, db |
| TCP | 0.0.0.0/0 | 인터넷 아웃바운드 | Squid VM → Internet | squid-vm |

### 5.2 포트 대역 설명

#### NodePort 범위 (30000-32767)

Kubernetes에서 서비스를 NodePort 타입으로 노출할 때 사용하는 포트 범위입니다.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: ingress
  namespace: ingress-nginx
spec:
  type: NodePort
  selector:
    app: ingress-nginx
  ports:
    - port: 443
      targetPort: 443
      nodePort: 30443  # 30000-32767 범위 내
```

이 포트 범위는 User LB가 K8s 노드로 트래픽을 라우팅할 때 사용됩니다.

---

## 6. 운영 가이드

### 6.1 SSH ProxyJump를 통한 Bastion 접근

Bastion 호스트를 통해 프라이빗 리소스에 접근하는 방법입니다.

#### 설정 1: 데이터베이스 접근

**SSH 설정 파일 (~/.ssh/config)**:

```bash
# Bastion-DB 호스트 정의
Host bastion-db
  HostName <bastion-db-public-ip>
  User ec2-user
  IdentityFile ~/.ssh/key-admin.pem
  StrictHostKeyChecking no
  UserKnownHostsFile /dev/null

# 터널 통과 후 DB VM 접근 (경우에 따라)
Host db-private
  HostName <db-private-ip>
  User ec2-user
  IdentityFile ~/.ssh/key-admin.pem
  ProxyJump bastion-db
```

**SSH 터널을 이용한 EPAS 접근**:

```bash
# 5444 포트를 로컬 5444로 포워딩
ssh -i ~/.ssh/key-admin.pem \
    -L 5444:10.10.20.10:5444 \
    ec2-user@<bastion-db-public-ip> \
    -N -v

# 별도 터미널에서 psql 실행
psql -h localhost -p 5444 -U admin -d mydatabase
```

#### 설정 2: Kubernetes 클러스터 접근

**SSH 설정 파일**:

```bash
Host bastion-was
  HostName <bastion-was-public-ip>
  User ec2-user
  IdentityFile ~/.ssh/key-admin.pem
  StrictHostKeyChecking no
  UserKnownHostsFile /dev/null
```

**kubectl 프록시 설정**:

```bash
# 6443 포트를 로컬 6443으로 포워딩
ssh -i ~/.ssh/key-admin.pem \
    -L 6443:10.10.10.10:6443 \
    ec2-user@<bastion-was-public-ip> \
    -N -v

# 별도 터미널에서 kubeconfig 업데이트
kubectl config set-cluster scp-prod --server=https://localhost:6443
kubectl config use-context scp-prod
kubectl get nodes
```

### 6.2 kubectl 설정 (Kubeconfig)

**~/.kube/config**:

```yaml
apiVersion: v1
kind: Config
clusters:
  - name: scp-prod
    cluster:
      server: https://10.10.10.10:6443  # K8s API 서버 (프라이빗 IP)
      certificate-authority-data: <BASE64_CA_CERT>
contexts:
  - name: scp-prod
    context:
      cluster: scp-prod
      user: admin
current-context: scp-prod
users:
  - name: admin
    user:
      client-certificate-data: <BASE64_CLIENT_CERT>
      client-key-data: <BASE64_CLIENT_KEY>
```

**프라이빗 클러스터 접근 시 대안**:

```bash
# Bastion을 ProxyCommand로 사용
kubectl --kubeconfig=~/.kube/config \
  --server=https://10.10.10.10:6443 \
  get nodes
```

### 6.3 Squid 프록시 환경 변수

프라이빗 서브넷의 VM에서 인터넷 접근 시 프록시 설정이 필요합니다.

#### Bash/Shell 환경

```bash
# /etc/profile.d/proxy.sh (모든 사용자에게 적용)
export http_proxy="http://10.10.30.10:3128"
export https_proxy="http://10.10.30.10:3128"
export HTTP_PROXY="http://10.10.30.10:3128"
export HTTPS_PROXY="http://10.10.30.10:3128"
export no_proxy="localhost,127.0.0.1,10.10.0.0/16"
```

#### Docker/Containerd 설정

**Docker daemon.json**:

```json
{
  "proxies": {
    "default": {
      "httpProxy": "http://10.10.30.10:3128",
      "httpsProxy": "http://10.10.30.10:3128",
      "noProxy": "localhost,127.0.0.1,10.10.0.0/16"
    }
  }
}
```

**Containerd (CRI)**:

```toml
[plugins]
  [plugins."io.containerd.grpc.v1.cri"]
    [plugins."io.containerd.grpc.v1.cri".containerd.runtimes.runc]
      base_runtime_engines = [
        {
          name = "runc"
          runtime_engine = "/usr/bin/runc"
          runtime_root = ""
          privileged_without_host_devices = false
          container_annotations = []
          pod_annotations = []
          container_annotations_append = false
          pod_annotations_append = false
          container_runtimes = []
          status_on_timeout = ""
          runtimes = []
        }
      ]
```

#### APT/YUM 패키지 매니저

**apt (Debian/Ubuntu)**:

```bash
# /etc/apt/apt.conf.d/95proxies
Acquire::http::Proxy "http://10.10.30.10:3128/";
Acquire::https::Proxy "http://10.10.30.10:3128/";
```

**yum (RHEL/CentOS)**:

```bash
# /etc/yum.conf
[main]
proxy = http://10.10.30.10:3128
```

### 6.4 Terraform 네트워크 리소스 배포 예시

```hcl
# modules/scp-network/main.tf

# VPC 생성
resource "scp_vpc" "main" {
  name              = "vpc-gitops-${var.environment}"
  cidr_block        = var.vpc_cidr  # 10.10.0.0/16
  enable_dns_support = true
  enable_dns_hostnames = true

  tags = merge(var.common_tags, {
    Name = "vpc-gitops-${var.environment}"
  })
}

# Public Subnet
resource "scp_subnet" "public" {
  name              = "subnet-public-${var.environment}"
  vpc_id            = scp_vpc.main.id
  cidr_block        = var.public_subnet_cidr  # 10.10.1.0/24
  availability_zone = data.scp_availability_zones.available.zones[0].name
  map_public_ip_on_launch = true

  tags = merge(var.common_tags, {
    Name = "subnet-public-${var.environment}"
    Type = "public"
  })
}

# Private K8s Subnet
resource "scp_subnet" "private_k8s" {
  name              = "subnet-private-k8s-${var.environment}"
  vpc_id            = scp_vpc.main.id
  cidr_block        = var.private_k8s_subnet_cidr  # 10.10.10.0/24
  availability_zone = data.scp_availability_zones.available.zones[0].name

  tags = merge(var.common_tags, {
    Name = "subnet-private-k8s-${var.environment}"
    Type = "private"
  })
}

# Private DB Subnet
resource "scp_subnet" "private_db" {
  name              = "subnet-private-db-${var.environment}"
  vpc_id            = scp_vpc.main.id
  cidr_block        = var.private_db_subnet_cidr  # 10.10.20.0/24
  availability_zone = data.scp_availability_zones.available.zones[1].name

  tags = merge(var.common_tags, {
    Name = "subnet-private-db-${var.environment}"
    Type = "private"
  })
}

# Private Proxy Subnet
resource "scp_subnet" "private_proxy" {
  name              = "subnet-private-proxy-${var.environment}"
  vpc_id            = scp_vpc.main.id
  cidr_block        = var.private_proxy_subnet_cidr  # 10.10.30.0/24
  availability_zone = data.scp_availability_zones.available.zones[0].name

  tags = merge(var.common_tags, {
    Name = "subnet-private-proxy-${var.environment}"
    Type = "private"
  })
}

# Internet Gateway
resource "scp_internet_gateway" "main" {
  name   = "igw-${var.environment}"
  vpc_id = scp_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "igw-${var.environment}"
  })
}

# NAT Gateway (Public Subnet 내)
resource "scp_elastic_ip" "nat" {
  domain = "vpc"

  tags = merge(var.common_tags, {
    Name = "eip-nat-${var.environment}"
  })
}

resource "scp_nat_gateway" "main" {
  allocation_id = scp_elastic_ip.nat.id
  subnet_id     = scp_subnet.public.id

  tags = merge(var.common_tags, {
    Name = "nat-${var.environment}"
  })

  depends_on = [scp_internet_gateway.main]
}

# Route Table: Public
resource "scp_route_table" "public" {
  name   = "rt-public-${var.environment}"
  vpc_id = scp_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "rt-public-${var.environment}"
  })
}

resource "scp_route" "public_igw" {
  route_table_id         = scp_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = scp_internet_gateway.main.id
}

resource "scp_route_table_association" "public" {
  subnet_id      = scp_subnet.public.id
  route_table_id = scp_route_table.public.id
}

# Route Table: Private (NAT를 통한 아웃바운드)
resource "scp_route_table" "private" {
  name   = "rt-private-${var.environment}"
  vpc_id = scp_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "rt-private-${var.environment}"
  })
}

resource "scp_route" "private_nat" {
  route_table_id       = scp_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id       = scp_nat_gateway.main.id
}

resource "scp_route_table_association" "private_k8s" {
  subnet_id      = scp_subnet.private_k8s.id
  route_table_id = scp_route_table.private.id
}

resource "scp_route_table_association" "private_db" {
  subnet_id      = scp_subnet.private_db.id
  route_table_id = scp_route_table.private.id
}

resource "scp_route_table_association" "private_proxy" {
  subnet_id      = scp_subnet.private_proxy.id
  route_table_id = scp_route_table.private.id
}
```

---

## 7. 보안 고려사항

### 7.1 0.0.0.0/0 미사용 원칙

**규칙**: 외부(인터넷)에서의 직접 접근은 명시적으로 제한된 CIDR만 허용합니다.

**예시 - 잘못된 구성**:

```hcl
# ❌ 위험: 모든 곳에서 SSH 가능
ingress {
  from_port   = 22
  to_port     = 22
  protocol    = "tcp"
  cidr_blocks = ["0.0.0.0/0"]  # 금지!
}
```

**올바른 구성**:

```hcl
# ✅ 안전: 운영자 CIDR만 허용
ingress {
  from_port   = 22
  to_port     = 22
  protocol    = "tcp"
  cidr_blocks = [var.admin_cidr]  # 203.0.113.0/24 등
  description = "SSH from admin office"
}
```

### 7.2 user_access_cidr 설정 권장사항

**user_access_cidr**는 최종 사용자가 애플리케이션에 접근하는 IP 범위입니다.

#### 권장 사항

| 시나리오 | CIDR | 설명 |
|---------|------|------|
| 특정 기업 네트워크 | 203.0.113.0/24 | 회사 공인 IP |
| 여러 오피스 | 203.0.113.0/24, 198.51.100.0/24 | 여러 범위 지정 |
| 모든 인터넷 사용자 | 0.0.0.0/0 | 공개 서비스 (WAF + DDoS 필수) |

#### 설정 예시

**variables.tf**:

```hcl
variable "user_access_cidr" {
  description = "CIDR range for end-user access to public services"
  type        = string
  default     = "0.0.0.0/0"  # 환경에 따라 제한

  validation {
    condition     = can(cidrhost(var.user_access_cidr, 0))
    error_message = "Invalid CIDR format for user_access_cidr"
  }
}

variable "admin_cidr" {
  description = "CIDR range for administrator SSH access"
  type        = string
  default     = "203.0.113.0/24"

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0))
    error_message = "Invalid CIDR format for admin_cidr"
  }
}
```

### 7.3 Bastion 호스트 보안 강화

**Security Hardening Checklist**:

```bash
# SSH 키 권한 설정 (로컬)
chmod 600 ~/.ssh/key-admin.pem

# Bastion 호스트 SSH 설정 (/etc/ssh/sshd_config)
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
AllowUsers ec2-user admin
ClientAliveInterval 300
ClientAliveCountMax 0  # 유휴 연결 종료

# 로그 모니터링
tail -f /var/log/auth.log  # SSH 접근 로그
tail -f /var/log/audit/audit.log  # 시스템 감사 로그

# 실시간 모니터링
watch -n 1 "netstat -tuln | grep ESTABLISHED"
```

### 7.4 네트워크 변경 점검 체크리스트

인프라 변경 시 다음 항목을 확인하세요:

- [ ] 모든 SG는 명시적 인바운드/아웃바운드 규칙 정의
- [ ] 0.0.0.0/0 규칙은 Squid VM 아웃바운드에만 존재
- [ ] admin_cidr과 user_access_cidr이 올바르게 설정됨
- [ ] 프라이빗 서브넷은 NAT를 통해서만 아웃바운드 가능
- [ ] 모든 리소스에 environment, team, managed-by 태그 포함
- [ ] prod 환경의 네트워크 리소스에 prevent_destroy = true 설정
- [ ] Terraform plan에서 의도하지 않은 SG 규칙 변경 없음

### 7.5 네트워크 모니터링 및 로깅

**FlowLogs 활성화**:

```hcl
resource "scp_flow_logs" "vpc" {
  name                    = "vpc-flowlogs-${var.environment}"
  resource_type           = "VPC"
  resource_id             = scp_vpc.main.id
  traffic_type            = "ALL"  # ACCEPT, REJECT, ALL
  log_destination_type    = "cloud-watch-logs"  # SCP Log Service
  log_destination_arn     = scp_log_group.vpc_flowlogs.arn

  tags = merge(var.common_tags, {
    Name = "vpc-flowlogs-${var.environment}"
  })
}

resource "scp_log_group" "vpc_flowlogs" {
  name              = "/scp/vpc-flowlogs/${var.environment}"
  retention_in_days = 30

  tags = merge(var.common_tags, {
    Name = "vpc-flowlogs-${var.environment}"
  })
}
```

**VPC Flow Logs 쿼리 예시** (CloudWatch Insights):

```sql
# 거부된 트래픽 조회
fields @timestamp, srcaddr, dstaddr, dstport, action
| filter action = "REJECT"
| stats count() by dstport

# 특정 포트로의 비정상 접근
fields @timestamp, srcaddr, dstport
| filter dstport = 22 and action = "REJECT"
| stats count() as rejected_ssh_attempts
```

---

## 참고

### 추가 자료

- [SCP 보안 그룹 설정 가이드](https://docs.samsung.com/scp/security-groups/)
- [SCP VPC 모범 사례](https://docs.samsung.com/scp/vpc-best-practices/)
- [Terraform SCP Provider - 네트워킹 리소스](https://registry.terraform.io/providers/SamsungSDSCloud/samsungcloudplatformv2/latest/docs)

### 용어 정의

| 용어 | 설명 |
|------|------|
| **Bastion Host** | 보안 진입점 역할을 하는 호스트, SSH를 통해 프라이빗 리소스 접근 가능 |
| **ProxyJump** | SSH 클라이언트가 중간 호스트를 거쳐 최종 목표에 접근 (SSH -J) |
| **Security Group** | AWS/SCP의 가상 방화벽, 인바운드/아웃바운드 규칙으로 트래픽 제어 |
| **CIDR** | Classless Inter-Domain Routing, IP 주소 범위 표기법 (예: 10.10.0.0/16) |
| **NAT Gateway** | 프라이빗 서브넷의 인스턴스가 인터넷에 접근할 수 있도록 하는 서비스 |
| **NodePort** | Kubernetes 서비스 타입, 클러스터 외부에서 특정 포트로 접근 가능 |
| **Squid** | HTTP 캐싱 프록시 서버, 아웃바운드 트래픽 제어 및 로깅 용도 |
| **VPC Flow Logs** | VPC 내 네트워크 인터페이스 트래픽 로그, 감사 및 문제 진단 용도 |
| **mTLS** | Mutual TLS, 클라이언트-서버 양방향 인증서 기반 암호화 |
| **OTLP** | OpenTelemetry Protocol, 텔레메트리 데이터 전송 표준 프로토콜 |
| **NetworkPolicy** | Kubernetes 리소스, Pod 간 인그레스/이그레스 트래픽 제어 |

---

## 8. 네트워크 트러블슈팅

> 이 섹션은 SCP GitOps 환경에서 자주 발생하는 네트워크 문제의 진단 및 해결 절차를 다룹니다.

### 8.1 증상별 빠른 진단 가이드

| 증상 | 가능한 원인 | 첫 번째 확인 명령 |
|------|-------------|-------------------|
| Pod가 외부 인터넷에 연결 불가 | NAT Gateway 없음, Squid 프록시 차단 | `curl -x http://squid:3128 https://example.com` |
| 서비스 간 통신 거부 | NetworkPolicy 이그레스/인그레스 규칙 누락 | `kubectl describe networkpolicy -n <ns>` |
| Bastion SSH 접속 실패 | SG 인바운드 규칙 누락, admin_cidr 미설정 | SCP 콘솔에서 SG 인바운드 규칙 확인 |
| DB 연결 타임아웃 | SG 포트 차단, 잘못된 호스트/포트 | `nc -zv <db-host> <port>` (Bastion에서 실행) |
| Argo CD 저장소 연결 실패 | Squid 화이트리스트 미등록, Secret 없음 | Argo CD 콘솔 → Settings → Repositories |
| Pod 이미지 Pull 실패 | Harbor 도달 불가, imagePullSecret 없음 | `kubectl describe pod <pod> -n <ns>` |
| Istio 서비스 간 통신 차단 | mTLS 정책 충돌, AuthorizationPolicy 누락 | `istioctl analyze -n <ns>` |

---

### 8.2 계층별 진단 절차

네트워크 문제는 OSI 계층을 따라 아래에서 위로 진단합니다.

#### 계층 1: SCP 인프라 (VPC/SG/NAT)

```bash
# 1. Terraform 상태에서 SG 규칙 확인
cd environments/<env>
tofu show | grep -A 20 "security_group"

# 2. 현재 적용된 SG 인바운드 규칙 확인 (SCP CLI)
scp security-group describe --id <sg-id>

# 3. NAT Gateway 상태 확인 (프라이빗 서브넷 아웃바운드 필수)
scp nat-gateway describe --vpc-id <vpc-id>

# 4. Bastion에서 프라이빗 서브넷 리소스 연결 테스트
ssh -J admin@<bastion-ip> admin@<private-ip> "curl -s http://10.10.20.1"
```

**SG 규칙 누락 확인 포인트**:

```hcl
# modules/security/main.tf — admin_cidr이 비어있을 때 SSH 규칙이 생성되지 않음
# admin_cidr = [] → SSH 인바운드 없음 → Bastion 접근 불가
# 해결: environments/<env>/terraform.tfvars에서 admin_cidr 설정
admin_cidr       = ["10.0.0.0/8"]
user_access_cidr = ["10.0.0.0/8", "192.168.0.0/16"]
```

#### 계층 2: Kubernetes 네트워크 (NetworkPolicy)

```bash
# 1. 네임스페이스의 모든 NetworkPolicy 확인
kubectl get networkpolicy -n <namespace> -o yaml

# 2. 특정 Pod에 적용되는 NetworkPolicy 확인
kubectl describe networkpolicy <policy-name> -n <namespace>

# 3. NetworkPolicy 없는 네임스페이스 확인 (모든 트래픽 허용 상태)
kubectl get networkpolicy --all-namespaces | awk '{print $1}' | sort | uniq

# 4. Pod 간 연결 테스트 (임시 디버그 Pod)
kubectl run nettest --image=registry.example.com/tools/netshoot:v0.13 \
  --rm -it --restart=Never -n <source-ns> -- \
  curl -sv http://<service-name>.<target-ns>.svc.cluster.local:<port>

# 5. DNS 해석 테스트
kubectl run dnstest --image=registry.example.com/tools/netshoot:v0.13 \
  --rm -it --restart=Never -- \
  nslookup <service-name>.<namespace>.svc.cluster.local
```

**NetworkPolicy 디버깅 패턴**:

```yaml
# 문제: Pod A → Pod B 연결 거부
# 확인 순서:
# 1. Pod B의 NetworkPolicy에 Pod A를 허용하는 ingress 규칙이 있는가?
# 2. Pod A의 NetworkPolicy에 Pod B 방향 egress 규칙이 있는가?
# 3. 포트가 정확히 일치하는가? (TCP vs UDP, 포트 번호)

# 올바른 양방향 허용 예시 (monitoring → app 메트릭 수집)
---
# app 네임스페이스의 NetworkPolicy (ingress 허용)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-monitoring-scrape
  namespace: app
spec:
  podSelector:
    matchLabels:
      app.kubernetes.io/name: sample-app
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: monitoring
      ports:
        - protocol: TCP
          port: 8080   # 메트릭 포트
```

#### 계층 3: Istio 서비스 메시

```bash
# 1. Istio 설정 일관성 검사 (전체 네임스페이스)
istioctl analyze --all-namespaces

# 2. 특정 Pod의 Envoy 프록시 설정 확인
istioctl proxy-config cluster <pod-name>.<namespace>
istioctl proxy-config listener <pod-name>.<namespace>

# 3. mTLS 상태 확인 (STRICT vs PERMISSIVE)
kubectl get peerauthentication --all-namespaces

# 4. AuthorizationPolicy 확인
kubectl get authorizationpolicy --all-namespaces

# 5. Envoy 접근 로그 확인 (사이드카에서 직접)
kubectl logs <pod-name> -n <namespace> -c istio-proxy | tail -50

# 6. 평문(non-mTLS) 트래픽 비율 확인 (SigNoz/Prometheus 쿼리)
# istio_requests_total{connection_security_policy="none"} 값이 0이어야 STRICT 전환 가능
```

**Istio 403 Forbidden 진단**:

```bash
# AuthorizationPolicy가 원인인 경우
kubectl get authorizationpolicy -n <namespace> -o yaml
# → source.principals 또는 source.namespaces 설정 확인

# 임시 우회 테스트 (AuthorizationPolicy를 allow-all로 변경 후 재현 여부 확인)
# 주의: 테스트 후 반드시 원복
kubectl patch authorizationpolicy <name> -n <namespace> \
  --type=json -p='[{"op":"replace","path":"/spec/action","value":"ALLOW"}]'
```

---

### 8.3 Squid 프록시 트러블슈팅

프라이빗 서브넷의 Pod가 외부 인터넷에 연결해야 할 때 Squid 프록시를 경유합니다.

```bash
# 1. Squid Pod 상태 확인
kubectl get pod -n squid-proxy -l app=squid

# 2. Squid 접근 로그 확인 (차단된 도메인 확인)
kubectl logs -n squid-proxy -l app=squid --tail=100 | grep DENIED

# 3. Squid 프록시를 통한 연결 테스트
kubectl run squidtest --image=registry.example.com/tools/netshoot:v0.13 \
  --rm -it --restart=Never -- \
  curl -x http://squid-proxy.squid-proxy.svc.cluster.local:3128 \
  -sv https://registry.k8s.io

# 4. 화이트리스트에 도메인 추가 (Terraform 변수)
# environments/<env>/terraform.tfvars
squid_allowed_domains = [
  "service.example.internal",
  "registry.example.com",
  "git.example.com",
  "registry.k8s.io",
  ".helm.sh",
  # 추가 도메인:
  "pypi.org",
  "files.pythonhosted.org",
]
```

**Squid 화이트리스트 적용 후 반영**:

```bash
# Terraform apply 후 Squid ConfigMap이 업데이트되면 Pod 재시작 필요
kubectl rollout restart deployment/squid -n squid-proxy
kubectl rollout status deployment/squid -n squid-proxy
```

---

### 8.4 DNS 트러블슈팅

```bash
# 1. CoreDNS 상태 확인
kubectl get pod -n kube-system -l k8s-app=kube-dns
kubectl logs -n kube-system -l k8s-app=kube-dns --tail=50

# 2. 클러스터 내부 DNS 해석 테스트
kubectl run dnstest --image=registry.example.com/tools/netshoot:v0.13 \
  --rm -it --restart=Never -- bash -c "
    # 서비스 DNS 해석
    nslookup kubernetes.default.svc.cluster.local
    # 외부 DNS 해석 (CoreDNS → 업스트림 DNS 포워드)
    nslookup git.example.com
  "

# 3. NetworkPolicy에서 DNS(UDP 53) 이그레스 허용 여부 확인
# DNS가 차단되면 서비스 이름 해석 불가 → 연결 실패로 오인
kubectl get networkpolicy -A -o json | \
  python3 -c "
import sys, json
data = json.load(sys.stdin)
for item in data['items']:
    egress = item['spec'].get('egress', [])
    for rule in egress:
        for port in rule.get('ports', []):
            if port.get('port') == 53:
                print(item['metadata']['namespace'], item['metadata']['name'], '→ DNS 허용됨')
  "
```

**DNS 관련 흔한 실수**:

```yaml
# 잘못된 예: DNS 포트가 누락된 NetworkPolicy
egress:
  - to:
      - namespaceSelector: {}   # 모든 네임스페이스 허용이지만
    ports:
      - protocol: TCP
        port: 443               # TCP 443만 허용 → UDP 53 차단 → DNS 불가

# 올바른 예: DNS egress를 별도 규칙으로 항상 명시
egress:
  - ports:                      # to 없음 = 모든 대상에 허용
      - protocol: UDP
        port: 53
      - protocol: TCP
        port: 53
  - to:
      - namespaceSelector: {}
    ports:
      - protocol: TCP
        port: 443
```

---

### 8.5 이미지 Pull 실패 트러블슈팅

```bash
# 1. 이벤트에서 Pull 실패 원인 확인
kubectl describe pod <pod-name> -n <namespace> | grep -A 10 Events

# 2. imagePullSecret 존재 여부 확인
kubectl get secret scp-registry-secret -n <namespace>

# 3. Secret 내용 확인 (base64 디코딩)
kubectl get secret scp-registry-secret -n <namespace> \
  -o jsonpath='{.data.\.dockerconfigjson}' | base64 -d | python3 -m json.tool

# 4. Harbor 레지스트리 연결 테스트 (Bastion에서)
curl -u <user>:<password> \
  https://registry.example.com/v2/sample/app/tags/list

# 5. Secret이 없는 경우 생성
kubectl create secret docker-registry scp-registry-secret \
  --docker-server=registry.example.com \
  --docker-username=<harbor-user> \
  --docker-password=<harbor-password> \
  -n <namespace>
```

**imagePullSecret 누락 방지** — 네임스페이스 생성 시 자동 복사:

```bash
# 기존 Secret을 다른 네임스페이스로 복사
kubectl get secret scp-registry-secret -n default -o yaml | \
  sed 's/namespace: default/namespace: <target-ns>/' | \
  kubectl apply -f -
```

---

### 8.6 SCP VPC 피어링 및 Private Link

SCP 환경 간 프라이빗 통신이 필요한 경우(예: dev VPC ↔ staging VPC)에 활용합니다.

#### VPC 피어링 설정 (Terraform)

```hcl
# 피어링 연결 생성
resource "samsungcloudplatformv2_vpc_peering" "dev_to_staging" {
  name            = "peer-dev-staging"
  requester_vpc_id = samsungcloudplatformv2_vpc_vpc.dev.id
  accepter_vpc_id  = samsungcloudplatformv2_vpc_vpc.staging.id
  description     = "dev-staging 환경 간 내부 통신용 피어링"

  tags = {
    environment = "cross-env"
    managed-by  = "terraform"
    team        = "platform"
  }
}

# 피어링 경로를 위한 라우팅 테이블 업데이트
resource "samsungcloudplatformv2_vpc_route" "dev_to_staging_route" {
  vpc_id         = samsungcloudplatformv2_vpc_vpc.dev.id
  subnet_id      = samsungcloudplatformv2_vpc_subnet.dev_private.id
  destination    = "10.20.0.0/16"   # staging VPC CIDR
  next_hop_type  = "VPC_PEERING"
  next_hop_id    = samsungcloudplatformv2_vpc_peering.dev_to_staging.id
}
```

#### 피어링 연결 확인

```bash
# 피어링 상태 확인
scp vpc peering describe --id <peering-id>
# 상태가 ACTIVE여야 트래픽이 흐름

# 피어링된 VPC의 리소스에 ping 테스트 (Bastion에서)
# dev Bastion → staging 프라이빗 IP
ping 10.20.10.5

# 라우팅 테이블 확인
scp vpc route list --vpc-id <dev-vpc-id>
```

**피어링 시 보안 그룹 설정 주의사항**:

```hcl
# 피어링으로 라우팅이 연결되어도 SG에서 상대 VPC CIDR을 허용해야 함
resource "samsungcloudplatformv2_security_group_rule" "allow_staging_cidr" {
  security_group_id = samsungcloudplatformv2_security_group.main.id
  direction         = "ingress"
  ip_protocol       = "tcp"
  port_range_min    = 5432
  port_range_max    = 5432
  remote_ip_prefix  = "10.20.0.0/16"   # staging VPC CIDR
  description       = "staging 환경에서 DB 접근 허용 (피어링)"
}
```

---

### 8.7 VPC Flow Logs를 활용한 네트워크 감사

차단된 트래픽이 있을 때 Flow Logs를 통해 정확한 원인을 파악합니다.

```bash
# SCP 로그 서비스에서 Flow Log 쿼리 (CloudWatch Insights 형식)

# 특정 소스 IP에서 차단된 트래픽
fields @timestamp, srcaddr, dstaddr, dstport, protocol, action
| filter srcaddr = "10.10.10.100" and action = "REJECT"
| sort @timestamp desc
| limit 50

# 특정 포트로의 차단 현황 집계
fields dstport, action
| filter action = "REJECT"
| stats count() as rejected_count by dstport
| sort rejected_count desc

# 특정 시간대 비정상 트래픽 패턴 (외부→내부 대량 접근)
fields srcaddr, dstaddr
| filter action = "REJECT" and not ispresent(srcaddr) == false
| stats count() as attempts by srcaddr
| filter attempts > 100
| sort attempts desc
```

**Flow Logs 활성화 여부 확인**:

```bash
# 현재 VPC에 Flow Logs가 설정되어 있는지 확인
tofu show | grep -A 5 "scp_flow_logs"

# 미설정 시 modules/vpc/main.tf에 추가 (7.5절 예시 참고)
```

---

### 8.8 트러블슈팅 의사결정 트리

```
네트워크 연결 문제 발생
        │
        ▼
  Pod가 클러스터 외부에 연결?
  ├── YES → 프라이빗 서브넷인가?
  │         ├── YES → NAT Gateway 존재 확인
  │         │          → Squid 프록시 경유 확인
  │         │          → SG 아웃바운드 규칙 확인
  │         └── NO  → 퍼블릭 서브넷 SG 아웃바운드 확인
  └── NO  → Pod 간 통신 문제
             │
             ▼
        DNS 해석 되는가?
        ├── NO  → NetworkPolicy에 UDP 53 egress 확인
        └── YES → 연결 자체 차단
                   │
                   ▼
             Istio 사이드카 있는가?
             ├── YES → istioctl analyze 실행
             │          → AuthorizationPolicy 확인
             │          → mTLS 정책 확인
             └── NO  → NetworkPolicy ingress/egress 확인
                        → SCP SG 규칙 확인
                        → VPC Flow Logs 확인
```

---

## 관련 문서

| 문서 | 내용 |
|------|------|
| [SECURITY.md](./SECURITY.md) | 보안 정책·자격증명 관리·인시던트 대응 |
| [ARCHITECTURE.md](./ARCHITECTURE.md) | IaC·GitOps 아키텍처 전체 개요 |
| [operator-guide.md](./operator-guide.md) | Bastion 접근·운영 일상 절차 |

---

[상위 문서로 돌아가기 → README.md](../README.md)

> 마지막 업데이트: 2026-03-09

