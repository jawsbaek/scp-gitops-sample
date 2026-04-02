# 전체 아키텍처 개요

> SCP GitOps 인프라의 4-레이어 아키텍처와 환경별 독립 구조

---

## 목차

1. [4-레이어 아키텍처](#1-4-레이어-아키텍처)
2. [환경 독립성 원칙](#2-환경-독립성-원칙)
3. [기술 스택 전체도](#3-기술-스택-전체도)
4. [환경별 구성 비교](#4-환경별-구성-비교)
5. [컴포넌트 의존 관계](#5-컴포넌트-의존-관계)

---

## 1. 4-레이어 아키텍처

본 프로젝트는 관심사 분리 원칙에 따라 4개의 독립 레이어로 구성됩니다. 각 레이어는 서로 다른 변경 주기와 책임 영역을 가지며, 하위 레이어가 상위 레이어의 기반이 됩니다.

```mermaid
graph TB
    subgraph L4["레이어 4: 애플리케이션 (app-manifests/)"]
        direction LR
        APP_BASE["base/<br/>공통 매니페스트"]
        APP_OV["overlays/<br/>dev · staging · prod 오버레이"]
        APP_BASE --> APP_OV
    end

    subgraph L3["레이어 3: 정책 거버넌스 (policies/)"]
        direction LR
        OPA["OPA Rego<br/>Terraform 플랜 검증"]
        KYV["Kyverno<br/>런타임 Admission"]
        CONF["Conftest<br/>CI/CD 게이트"]
    end

    subgraph L2["레이어 2: GitOps 컨트롤 플레인 (gitops-control-plane/ · cluster-services/)"]
        direction LR
        ARGO["Argo CD<br/>App-of-Apps"]
        SVCS["클러스터 서비스<br/>OpenBao · SigNoz · Istio · cert-manager"]
    end

    subgraph L1["레이어 1: 인프라 기반 (modules/ · environments/)"]
        direction LR
        MOD["재사용 모듈<br/>VPC · SKE · DB · Security · Bastion"]
        ENV["환경 설정<br/>dev · staging · prod tfvars"]
        MOD --> ENV
    end

    L1 -->|"인프라 제공"| L2
    L2 -->|"플랫폼 제공"| L3
    L3 -->|"정책 적용"| L4
```

### 레이어별 변경 전략

| 레이어 | 변경 트리거 | 검증 방법 | 적용 방식 |
|--------|------------|-----------|-----------|
| **L1 인프라** | 인프라 요구사항 변경 | `tofu plan` → 리뷰 | `tofu apply` (수동) |
| **L2 컨트롤 플레인** | 클러스터 서비스 업그레이드 | Helm lint → PR | Argo CD 자동 동기화 |
| **L3 정책** | 보안/컴플라이언스 요건 변경 | OPA 단위 테스트 (31개) | PR → 배포 |
| **L4 앱** | 기능 개발/배포 | CI 검증 → PR | Argo CD 자동 동기화 |

---

## 2. 환경 독립성 원칙

각 환경(dev / staging / prod)은 **공유 자원 없이** 완전히 독립된 SCP 인프라를 운영합니다. 이 GitHub 저장소는 **템플릿**이며, 실제 GitOps 소스는 각 환경별 GitLab 저장소입니다.

```mermaid
graph TD
    GH["GitHub Template Repo<br/>(이 저장소 — 템플릿/기준)"]

    GH -->|"템플릿 기반"| GL_DEV["GitLab DEV Repo<br/>git.example.com/dev"]
    GH -->|"템플릿 기반"| GL_STG["GitLab STAGING Repo<br/>git.example.com/staging"]
    GH -->|"템플릿 기반"| GL_PRD["GitLab PROD Repo<br/>git.example.com/prod"]

    subgraph DEV["DEV 독립 환경 — kr-west1"]
        direction TB
        GL_DEV -->|"Auto-Sync"| ARGO_DEV["Argo CD"]
        ARGO_DEV --> SKE_DEV["SKE 클러스터 v1.32.8<br/>system / app / signoz 풀"]
        VPC_DEV["VPC 10.10.0.0/16<br/>SCP Object Storage<br/>EPAS · Redis"]
    end

    subgraph STG["STAGING 독립 환경 — kr-west1"]
        direction TB
        GL_STG -->|"Auto-Sync"| ARGO_STG["Argo CD"]
        ARGO_STG --> SKE_STG["SKE 클러스터 v1.32.8<br/>system / app / signoz / ai 풀"]
        VPC_STG["VPC 10.20.0.0/16<br/>멀티 AZ · HA"]
    end

    subgraph PRD["PROD 독립 환경 — kr-west1"]
        direction TB
        GL_PRD -->|"수동 승인"| ARGO_PRD["Argo CD"]
        ARGO_PRD --> SKE_PRD["SKE 클러스터 v1.32.8<br/>system / app / signoz / ai / batch 풀"]
        VPC_PRD["VPC 10.30.0.0/16<br/>멀티 AZ · HA · prevent_destroy"]
    end
```

### 환경 독립성이 보장하는 것

- **장애 격리**: dev 장애가 staging/prod에 영향 없음
- **보안 경계**: 환경 간 네트워크 통신 없음 (별도 VPC, 피어링 없음)
- **독립 릴리스**: 각 환경이 서로 다른 앱 버전 운영 가능
- **개별 접근 제어**: 환경별 IAM 역할 분리

---

## 3. 기술 스택 전체도

```mermaid
graph LR
    subgraph SRC["소스 제어 레이어"]
        GH2["GitHub<br/>feature/* → main"]
        GL["GitLab<br/>git.example.com<br/>(환경별 GitOps 소스)"]
    end

    subgraph IAC["IaC 레이어"]
        TF["OpenTofu 1.11.5<br/>samsungcloudplatformv2 v3.1.7"]
        BACK["SCP Object Storage<br/>tfstate 백엔드 (AES256 암호화)"]
        TF --> BACK
    end

    subgraph GITOPS["GitOps 레이어"]
        ARGO2["Argo CD 2.x<br/>ApplicationSet"]
        HELM["Helm 차트<br/>registry.example.com (OCI)"]
        KUST["Kustomize<br/>환경별 오버레이"]
        ARGO2 --> HELM
        ARGO2 --> KUST
    end

    subgraph INFRA["SCP 인프라 레이어"]
        SKE2["SKE (Samsung Kubernetes Engine)<br/>v1.32.8"]
        VPC2["SCP VPC<br/>서브넷 · IGW · NAT"]
        LB["SCP 로드밸런서<br/>(콘솔 수동 관리)"]
        DB["SCP DBaaS<br/>EPAS · Redis"]
    end

    subgraph SEC["보안 / 정책 레이어"]
        OPA2["OPA + Conftest<br/>IaC 플랜 검증"]
        KYV2["Kyverno<br/>런타임 Admission"]
        VAULT["OpenBao<br/>시크릿 관리"]
        CERT["cert-manager<br/>TLS 인증서"]
    end

    subgraph OBS["관측성 레이어"]
        SIGNOZ["SigNoz<br/>메트릭 · 트레이스 · 로그"]
        CH["ClickHouse<br/>분석 스토리지"]
        SIGNOZ --> CH
    end

    SRC --> IAC
    IAC --> INFRA
    SRC --> GITOPS
    GITOPS --> INFRA
    INFRA --> SEC
    INFRA --> OBS
```

### 핵심 도구 버전 매트릭스

| 컴포넌트 | 버전 | 역할 |
|----------|------|------|
| OpenTofu | 1.11.5 | IaC 엔진 |
| samsungcloudplatformv2 | v3.1.7 | SCP Provider |
| Kubernetes (SKE) | v1.32.8 | 컨테이너 오케스트레이션 |
| Argo CD | 2.x | GitOps 엔진 |
| Kyverno | 1.x | 런타임 정책 |
| OpenBao | Vault 호환 | 시크릿 관리 |
| SigNoz | 최신 안정 | 관측성 플랫폼 |
| Istio (Ambient) | 최신 안정 | 서비스 메시 |

---

## 4. 환경별 구성 비교

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| **리전** | kr-west1 | kr-west1 | kr-west1 |
| **가용 영역** | 단일 (kr-west1a) | 멀티 AZ | 멀티 AZ |
| **VPC CIDR** | 10.10.0.0/16 | 10.20.0.0/16 | 10.30.0.0/16 |
| **HA 구성** | 없음 | 있음 | 있음 |
| **Argo CD 동기화** | 자동 | 자동 | 수동 승인 |
| **prevent_destroy** | 없음 | 없음 | 있음 |
| **노드 풀 수** | 3 (system·app·signoz) | 4 (+ai) | 5 (+batch) |
| **기본 노드 타입** | s1v4m8 | s1v8m16 | s1v8m16 |
| **오토스케일 풀** | app (1~3) | app·ai | app·ai·batch |
| **LB 관리** | 콘솔 수동 | 콘솔 수동 | 콘솔 수동 |

> **노드 타입 표기법**: `s1v{vCore}m{GB}` — 예: `s1v4m8` = 4 vCore / 8 GB RAM

---

## 5. 컴포넌트 의존 관계

SKE 클러스터 내 컴포넌트의 설치 순서와 의존 관계입니다.

```mermaid
graph TD
    SKE3["SKE 클러스터 (SCP)"]

    SKE3 --> CM["cert-manager<br/>TLS 인증서 발급"]
    SKE3 --> KYV3["Kyverno<br/>Admission Webhook"]

    CM --> ARGO3["Argo CD<br/>GitOps 엔진"]
    KYV3 --> ARGO3

    ARGO3 --> OB["OpenBao<br/>시크릿 관리"]
    ARGO3 --> ES["External Secrets Operator<br/>K8s 시크릿 동기화"]
    ARGO3 --> ISTIO["Istio Ambient Mesh<br/>서비스 메시"]
    ARGO3 --> SIGNOZ2["SigNoz<br/>관측성 플랫폼"]

    OB --> ES
    ES --> APP2["애플리케이션 워크로드"]
    ISTIO --> APP2
    CM --> APP2
```

### 설치 단계 요약

| 단계 | 컴포넌트 | 방법 | 비고 |
|------|----------|------|------|
| 0 | cert-manager | Helm (registry.example.com) | Argo CD 설치 전 필수 |
| 0 | Kyverno | Helm | Admission webhook |
| 1 | Argo CD | Helm | App-of-Apps 패턴 |
| 2 | OpenBao | Argo CD | 시크릿 관리 |
| 2 | External Secrets | Argo CD | OpenBao 연동 |
| 2 | Istio Ambient | Argo CD | 서비스 메시 |
| 3 | SigNoz | Argo CD | ClickHouse 포함 |
| 4 | 애플리케이션 | Argo CD | 비즈니스 워크로드 |

---

## 관련 문서

- [network-topology.md](./network-topology.md) — VPC/서브넷/보안그룹 상세
- [gitops-flow.md](./gitops-flow.md) — GitOps 워크플로우 전 과정
- [security-architecture.md](./security-architecture.md) — 보안 아키텍처 상세
- [docs/ARCHITECTURE.md](../ARCHITECTURE.md) — Provider 제약사항, 노드풀 설계
