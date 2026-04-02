# 네트워크 토폴로지 상세

> SCP VPC 구조, 서브넷 설계, 보안 그룹 매트릭스, Squid 프록시 트래픽 경로

---

## 목차

1. [전체 네트워크 토폴로지](#1-전체-네트워크-토폴로지)
2. [서브넷 역할 분리](#2-서브넷-역할-분리)
3. [트래픽 흐름 상세](#3-트래픽-흐름-상세)
4. [Squid 프록시 아키텍처](#4-squid-프록시-아키텍처)
5. [보안 그룹 매트릭스](#5-보안-그룹-매트릭스)
6. [환경별 CIDR 할당](#6-환경별-cidr-할당)

---

## 1. 전체 네트워크 토폴로지

```mermaid
graph TB
    INET["인터넷"]

    subgraph SCP["SCP kr-west1 리전"]
        IGW["SCP 인터넷 게이트웨이 (IGW)<br/>방화벽: exsmall 최대 5룰<br/>0.0.0.0/0 금지 — 관리자 IP만 허용"]

        subgraph VPC["VPC 10.10.0.0/16 (dev 예시)"]
            subgraph PUB["Public Subnet — 10.10.1.0/24"]
                BDB["Bastion-DB<br/>DB 접근 전용"]
                BWAS["Bastion-WAS<br/>K8s 접근 전용"]
                SQ["Squid VM<br/>포트 43128"]
                ULB["User LB<br/>(SCP 콘솔 수동)"]
            end

            subgraph K8S["Private K8s Subnet — 10.10.10.0/24"]
                SKE_W["SKE 워커 노드<br/>system · app · signoz 풀"]
                INGRESS["Istio Ingress<br/>포트 80 · 443"]
            end

            subgraph PRXY["Private Proxy Subnet — 10.10.30.0/24"]
                SLB["Squid 내부 LB<br/>(SCP 콘솔 수동)"]
            end

            subgraph DBS["Private DB Subnet — 10.10.20.0/24"]
                EPAS["EPAS<br/>PostgreSQL 호환<br/>포트 5432"]
                REDIS["Redis<br/>포트 6379"]
            end

            NAT["NAT 게이트웨이"]
        end

        OBJ["SCP Object Storage<br/>tfstate 버킷<br/>AES256 암호화"]
    end

    INET -->|"관리자 IP만"| IGW
    IGW --> PUB
    IGW <-->|"아웃바운드"| NAT

    SKE_W -->|"아웃바운드 → 포트 43128"| SLB
    SLB --> SQ
    SQ -->|"허용된 도메인만"| IGW

    BDB -->|"SSH 터널 포트 5432"| EPAS
    BDB -->|"SSH 터널 포트 6379"| REDIS
    BWAS -->|"kubectl 포트 6443"| SKE_W
    ULB -->|"포트 80 · 443"| INGRESS
    NAT --> OBJ
```

---

## 2. 서브넷 역할 분리

### 역할별 서브넷 원칙

각 서브넷은 단일 목적을 가지며, 역할 간 통신은 보안 그룹으로 명시적으로 제어됩니다.

| 서브넷 | 게이트웨이 | 배치 리소스 | 외부 접근 |
|--------|-----------|------------|-----------|
| Public (10.x.1.0/24) | IGW | Bastion-DB, Bastion-WAS, Squid VM, User LB | 관리자 IP 직접 |
| Private K8s (10.x.10.0/24) | NAT | SKE 워커 노드, Istio Ingress | User LB 경유만 |
| Private DB (10.x.20.0/24) | NAT | EPAS, Redis | Bastion-DB 경유만 |
| Private Proxy (10.x.30.0/24) | NAT | Squid 내부 LB | K8s 노드에서만 |

### SCP 서브넷 제약사항

- **타입**: `GENERAL`만 지원 (`PUBLIC`/`PRIVATE` 미지원)
- **VPC당 GENERAL 서브넷 수**: 최대 3개 (dev 쿼터)
- **이름 길이**: 최대 20자
- **라우팅**: IGW/NAT는 SCP 콘솔 또는 Terraform으로 연결

```mermaid
graph LR
    subgraph QUOTA["dev 쿼터 — 서브넷 3개 제한"]
        S1["public-subnet<br/>10.10.1.0/24"]
        S2["private-k8s-subnet<br/>10.10.10.0/24"]
        S3["private-db-subnet<br/>10.10.20.0/24"]
    end

    NOTE["Squid 전용 private-proxy-subnet은<br/>쿼터 초과 시 K8s 서브넷과 통합"]
    QUOTA -.->|"쿼터 초과 시"| NOTE
```

---

## 3. 트래픽 흐름 상세

### 3.1 인바운드 트래픽 (외부 → 내부)

```mermaid
sequenceDiagram
    actor USER as 사용자
    participant IGW2 as IGW (방화벽)
    participant ULB2 as User LB
    participant INGRESS2 as Istio Ingress
    participant APP3 as 앱 Pod

    USER->>IGW2: HTTPS 요청 (443)
    Note over IGW2: 관리자 CIDR만 통과<br/>0.0.0.0/0 금지
    IGW2->>ULB2: 포워드
    ULB2->>INGRESS2: 내부 라우팅
    INGRESS2->>APP3: 서비스 라우팅
    APP3-->>USER: 응답
```

### 3.2 아웃바운드 트래픽 (K8s → 인터넷)

모든 K8s 노드의 외부 통신은 Squid 프록시를 반드시 경유합니다.

```mermaid
sequenceDiagram
    participant POD as K8s Pod
    participant SLB2 as Squid 내부 LB
    participant SQ2 as Squid VM
    participant IGW3 as IGW
    participant EXT as 외부 서비스

    POD->>SLB2: HTTP_PROXY=http://squid-lb:43128
    SLB2->>SQ2: 프록시 요청 전달
    Note over SQ2: 도메인 화이트리스트 검사<br/>허용: registry.example.com<br/>git.example.com 등
    SQ2->>IGW3: 허용된 도메인만 통과
    IGW3->>EXT: 외부 요청
    EXT-->>POD: 응답
```

### 3.3 관리자 접근 (SSH/kubectl)

```mermaid
graph LR
    ADMIN["관리자<br/>(허용 IP)"]
    IGW4["IGW<br/>(SSH 22 허용)"]

    subgraph JUMP["점프 서버"]
        BDB2["Bastion-DB"]
        BWAS2["Bastion-WAS"]
    end

    ADMIN -->|"SSH 22"| IGW4
    IGW4 --> BDB2
    IGW4 --> BWAS2
    BDB2 -->|"SSH 터널 → 5432/6379"| EPAS2["EPAS · Redis"]
    BWAS2 -->|"kubectl 6443"| SKE2["SKE API Server"]
```

---

## 4. Squid 프록시 아키텍처

### 4.1 구성 요소

| 컴포넌트 | 위치 | 역할 |
|----------|------|------|
| Squid VM | Public Subnet | 실제 프록시 처리, 도메인 필터링 |
| Squid 내부 LB | Private Proxy Subnet | K8s → Squid 트래픽 부하분산 |
| 화이트리스트 | Squid 설정 | 허용 도메인 목록 |

### 4.2 허용 도메인 카테고리

```mermaid
mindmap
    root((Squid<br/>화이트리스트))
        SCP 서비스
            registry.example.com
            git.example.com
            service.example.internal
            service.example-cloud.com
        Kubernetes
            k8s.io
            registry.k8s.io
        보안 피드
            CRL 서버
            OCSP 서버
        패키지 관리
            pypi.org
            npmjs.org
```

### 4.3 프록시 포트 규칙

| 방향 | 출발지 | 목적지 | 포트 | 용도 |
|------|--------|--------|------|------|
| 인바운드 | K8s 서브넷 | Squid VM | 43128 | HTTP 프록시 |
| 인바운드 | K8s 서브넷 | Squid VM | 43129 | HTTPS 터널 (CONNECT) |
| 아웃바운드 | Squid VM | IGW | 80, 443 | 외부 요청 |

---

## 5. 보안 그룹 매트릭스

### 보안 그룹 인바운드 규칙 요약

아래 매트릭스에서 행은 출발지, 열은 목적지 보안 그룹입니다.

| 출발지 \ 목적지 | sg-bastion | sg-k8s | sg-db | sg-squid |
|----------------|-----------|--------|-------|----------|
| **관리자 CIDR** | SSH 22 | — | — | — |
| **sg-bastion** | — | kubectl 6443 | 5432, 6379 | — |
| **sg-k8s** | — | 내부 전체 | 5432, 6379 | 43128, 43129 |
| **sg-squid** | — | — | — | — |
| **User LB** | — | 80, 443 | — | — |

> **SCP IGW 방화벽 주의**: `exsmall` 사이즈는 최대 5개 룰 제한. 0.0.0.0/0 CIDR 금지. 관리자 공인 IP를 명시적으로 지정해야 합니다.

### SCP 방화벽 vs 보안 그룹 차이

| 항목 | SCP 방화벽 (IGW) | SCP 보안 그룹 (VPC 내) |
|------|-----------------|----------------------|
| 적용 위치 | 인터넷 게이트웨이 | VPC 내부 인스턴스 |
| 룰 제한 | exsmall: 5룰 | 제한 없음 |
| 와일드카드 CIDR | 금지 | 허용 |
| 상태 추적 | Stateless | Stateful |

---

## 6. 환경별 CIDR 할당

```mermaid
graph TD
    subgraph CIDR["CIDR 할당 계획"]
        DEV_VPC["DEV VPC<br/>10.10.0.0/16"]
        STG_VPC["STAGING VPC<br/>10.20.0.0/16"]
        PRD_VPC["PROD VPC<br/>10.30.0.0/16"]
    end

    subgraph DEV_SUB["DEV 서브넷"]
        D1["Public 10.10.1.0/24"]
        D2["K8s 10.10.10.0/24"]
        D3["DB 10.10.20.0/24"]
        D4["Proxy 10.10.30.0/24"]
    end

    subgraph STG_SUB["STAGING 서브넷 (멀티 AZ)"]
        S1["Public-1a 10.20.1.0/24"]
        S2["Public-1b 10.20.2.0/24"]
        S3["K8s-1a 10.20.10.0/24"]
        S4["K8s-1b 10.20.11.0/24"]
        S5["DB-1a 10.20.20.0/24"]
        S6["DB-1b 10.20.21.0/24"]
    end

    DEV_VPC --> DEV_SUB
    STG_VPC --> STG_SUB
```

### 수퍼넷 설계 (멀티 AZ 보안 그룹 단순화)

멀티 AZ 환경에서 동일 역할의 서브넷 쌍을 `/23` 수퍼넷으로 묶어 보안 그룹 규칙 수를 최소화합니다.

| 역할 | AZ-a | AZ-b | 수퍼넷 (SG 룰) |
|------|------|------|----------------|
| Staging K8s | 10.20.10.0/24 | 10.20.11.0/24 | 10.20.10.0/23 |
| Staging DB | 10.20.20.0/24 | 10.20.21.0/24 | 10.20.20.0/23 |
| Prod K8s | 10.30.10.0/24 | 10.30.11.0/24 | 10.30.10.0/23 |
| Prod DB | 10.30.20.0/24 | 10.30.21.0/24 | 10.30.20.0/23 |

---

---

## 7. Transit Gateway 멀티 VPC 연결 토폴로지

SCP Transit Gateway를 중심으로 dev / staging / prod VPC를 허브-앤-스포크 구조로 연결합니다.

```mermaid
graph TB
    INET2["인터넷"]

    subgraph SCP_REGION["SCP kr-west1 리전"]
        TGW["SCP Transit Gateway\n(허브)"]

        subgraph DEV_VPC2["DEV VPC — 10.10.0.0/16"]
            DEV_IGW["IGW (방화벽)"]
            DEV_PUB["Public Subnet\n10.10.1.0/24\nBastion-DB · Bastion-WAS · Squid"]
            DEV_K8S["K8s Subnet\n10.10.10.0/24\nSKE 워커 노드"]
            DEV_DB["DB Subnet\n10.10.20.0/24\nEPAS · Redis"]
            DEV_NAT["NAT GW"]
        end

        subgraph STG_VPC["STAGING VPC — 10.20.0.0/16"]
            STG_IGW["IGW (방화벽)"]
            STG_PUB["Public Subnet\n10.20.1-2.0/24\nBastion (멀티 AZ)"]
            STG_K8S["K8s Subnet\n10.20.10-11.0/24\nSKE 워커 (2 AZ)"]
            STG_DB["DB Subnet\n10.20.20-21.0/24\nEPAS HA · Redis HA"]
            STG_NAT["NAT GW"]
        end

        subgraph PRD_VPC["PROD VPC — 10.30.0.0/16"]
            PRD_IGW["IGW (방화벽)"]
            PRD_PUB["Public Subnet\n10.30.1-2.0/24\nBastion (멀티 AZ)"]
            PRD_K8S["K8s Subnet\n10.30.10-11.0/24\nSKE 워커 (2 AZ)"]
            PRD_DB["DB Subnet\n10.30.20-21.0/24\nEPAS HA · Redis HA"]
            PRD_NAT["NAT GW"]
        end

        OBJ2["SCP Object Storage\ntfstate 버킷 (AES256)"]
        ARGOCD2["Argo CD\n(dev/staging/prod 관리)"]
    end

    INET2 -->|"관리자 IP만"| DEV_IGW
    INET2 -->|"관리자 IP만"| STG_IGW
    INET2 -->|"관리자 IP만"| PRD_IGW

    DEV_IGW --> DEV_PUB
    STG_IGW --> STG_PUB
    PRD_IGW --> PRD_PUB

    DEV_NAT --> TGW
    STG_NAT --> TGW
    PRD_NAT --> TGW

    TGW -->|"환경 간 격리\n라우팅 테이블로 제어"| OBJ2

    DEV_PUB -->|"kubectl"| DEV_K8S
    DEV_PUB -->|"SSH 터널"| DEV_DB
    STG_PUB -->|"kubectl"| STG_K8S
    PRD_PUB -->|"kubectl"| PRD_K8S

    ARGOCD2 -->|"Sync"| DEV_K8S
    ARGOCD2 -->|"Sync"| STG_K8S
    ARGOCD2 -->|"수동 승인"| PRD_K8S
```

### Transit Gateway 라우팅 정책

| 출발 VPC | 목적 VPC | 허용 여부 | 이유 |
|---------|---------|:---:|------|
| dev | staging | ❌ | 환경 격리 |
| dev | prod | ❌ | 환경 격리 |
| staging | prod | ❌ | 환경 격리 |
| 모든 VPC | Object Storage | ✅ | tfstate 공유 |
| 모든 VPC | Argo CD | ✅ | GitOps 관리 |

> Transit Gateway는 환경 간 직접 통신을 차단하여 dev 코드/데이터가 prod에 영향을 줄 수 없도록 격리합니다.

---

## 관련 문서

- [docs/NETWORK.md](../NETWORK.md) — 보안 그룹 규칙 상세, 포트 레퍼런스
- [security-architecture.md](./security-architecture.md) — 보안 정책 및 암호화
- [overview.md](./overview.md) — 전체 아키텍처 개요
