# SCP GitOps 아키텍처 상세 문서

> Samsung Cloud Platform 기반 GitOps 아키텍처 (OpenTofu 1.11.5 / samsungcloudplatformv2 v3.1.7)

---

## 목차

1. [아키텍처 개요](#1-아키텍처-개요)
2. [독립 환경 아키텍처](#2-독립-환경-아키텍처-per-environment-independent)
3. [IaC 엔진: SCP OpenTofu Provider v2 (samsungcloudplatformv2)](#3-iac-엔진-scp-opentofu-provider-v2-samsungcloudplatformv2)
4. [GitOps 엔진: Argo CD](#4-gitops-엔진-argo-cd)
5. [Policy-as-Code: OPA + Kyverno](#5-policy-as-code-opa--kyverno)
6. [상태 파일 관리](#6-상태-파일-관리)
7. [AIOps 통합](#7-aiops-통합)
8. [WebAssembly 런타임 통합](#8-webassembly-런타임-통합-계획-단계--미구현)
9. [대안 도구 비교](#9-대안-도구-비교)
10. [SKE 노드 풀 아키텍처](#10-ske-노드-풀-아키텍처)

---

## 1. 아키텍처 개요

> **TL;DR** — 이 프로젝트는 Git을 단일 진실 원천으로 삼아 SCP 인프라 전체를 코드로 관리합니다. 개발자는 Git에 PR을 올리면 정책 검증 → 인프라 프로비저닝 → 앱 배포가 자동으로 이어집니다.

### 설계 원칙

| 원칙 | 구현 방식 |
|------|-----------|
| **선언적 관리** | 모든 인프라와 앱을 Git에 코드로 정의 |
| **단일 진실 원천** | GitHub 저장소 = 인프라 상태의 유일한 기준 |
| **불변 인프라** | 변경 시 재생성, 수정 금지 |
| **정책 우선** | 모든 변경은 정책 검증 후 적용 |
| **관측 가능성** | 모든 변경과 드리프트를 추적 |
| **자주권 보호** | 데이터 및 제어 평면의 국내 상주 보장 |

### 기술 스택 요약

```mermaid
graph LR
    subgraph SRC["소스 제어"]
        GH["GitHub<br/>GitFlow 브랜치 전략"]
    end
    subgraph IAC["IaC 레이어"]
        TF["OpenTofu 1.11.5<br/>samsungcloudplatformv2 v3.1.7"]
    end
    subgraph GITOPS["GitOps 레이어"]
        ARGO["Argo CD 2.x<br/>ApplicationSet"]
    end
    subgraph CONTAINER["컨테이너 레이어"]
        SKE["SCP SKE<br/>Kubernetes v1.32.8"]
    end
    subgraph POLICY["정책 / 보안"]
        OPA["Kyverno"]
        SEC["Checkov + tfsec<br/>+ Trivy"]
    end
    subgraph OBS["관측성 / 운영"]
        MON["Prometheus + Grafana<br/>+ Jaeger"]
        LOG["OpenSearch<br/>+ Fluent Bit"]
        VAULT["OpenBao<br/>시크릿 관리"]
        AI["SCP AI Service<br/>드리프트 감지"]
    end

    SRC --> IAC --> GITOPS --> CONTAINER
    CONTAINER --> POLICY
    CONTAINER --> OBS
```

---

## 2. 독립 환경 아키텍처 (Per-Environment Independent)

> **TL;DR** — dev / staging / prod 각각이 완전히 독립된 VPC, SKE 클러스터, Argo CD 인스턴스를 가집니다. 이 GitHub 저장소는 **템플릿**이고, 실제 GitOps 소스는 각 환경별 GitLab 저장소입니다.

### 개념 설명

각 환경(dev / staging / prod)은 **완전히 독립된 SCP 인프라**를 가집니다. 공유 허브 클러스터 없이, 각 환경이 자체 VPC, SKE 클러스터, Argo CD 인스턴스를 소유합니다.

이 GitHub 저장소는 **템플릿**으로 작동하며, 각 환경은 이를 기반으로 구성된 **GitLab 저장소**를 가집니다. Argo CD는 GitHub가 아닌 **각 환경의 GitLab 저장소**를 GitOps 소스로 사용합니다.

### 환경별 클러스터 구성 요소

각 환경 클러스터는 동일한 컴포넌트 구조를 가집니다:

```mermaid
graph TD
    subgraph ENV["환경 클러스터 (SKE) — dev / staging / prod 공통 구조"]
        subgraph ARGO["Argo CD (GitLab 소스)"]
            API["API Server<br/>GitOps 제어 평면"]
            REPO["Repo Server<br/>GitLab 동기화"]
            AC["Application Controller<br/>상태 관리"]
            ASET["ApplicationSet Controller<br/>다중 앱 생성"]
        end
        subgraph POL["정책 엔진"]
            OPA["Kyverno<br/>Admission Webhook"]
            KYV["Kyverno<br/>정책 컨트롤러"]
        end
        subgraph AUTH["인증 관리"]
            CERT["cert-manager<br/>TLS 인증서"]
            ES["external-secrets<br/>OpenBao 연동"]
        end
        subgraph OBS["관측성"]
            PROM["Prometheus<br/>메트릭 수집"]
            GRAF["Grafana<br/>시각화"]
            JAEG["Jaeger<br/>분산 추적"]
        end
    end

    GL["GitLab Repo<br/>(환경별)"] -->|"GitOps 소스"| ARGO
```

---

## 3. IaC 엔진: SCP OpenTofu Provider v2 (samsungcloudplatformv2)

> **TL;DR** — 인프라는 OpenTofu(오픈소스 Terraform 대체)와 SCP 전용 Provider `samsungcloudplatformv2 v3.1.7`로 선언합니다. 자격 증명은 코드에 절대 넣지 않고 `~/.scpconf` 또는 환경변수를 사용합니다.

### Provider 설정

```hcl
# providers.tf (OpenTofu >= 1.11.5)
terraform {
  required_providers {
    samsungcloudplatformv2 = {
      source  = "SamsungSDSCloud/samsungcloudplatformv2"
      version = "~> 3.1"
    }
  }
}

provider "samsungcloudplatformv2" {
  auth_url       = "https://iam.example-cloud.com/v1"
  default_region = "kr-west1"
  # ⚠️ account_id 절대 설정 금지 — HMAC 서명 방식으로 전환되어 모든 API 401 반환
  # 자격 증명: ~/.scpconf 또는 환경변수 (SCP_ACCESS_KEY_ID, SCP_SECRET_ACCESS_KEY)
}
```

### SCP Provider v3 주요 리소스

| 리소스 | 설명 |
|--------|------|
| `samsungcloudplatformv2_ske_cluster_cluster` | Samsung Kubernetes Engine 클러스터 |
| `samsungcloudplatformv2_ske_cluster_node_pool` | SKE 노드 풀 (자동 확장 지원) |
| `samsungcloudplatformv2_vpc_vpc` | Virtual Private Cloud |
| `samsungcloudplatformv2_vpc_subnet` | VPC 서브넷 |
| `samsungcloudplatformv2_vpc_internet_gateway` | 인터넷 게이트웨이 |
| `samsungcloudplatformv2_vpc_nat_gateway` | NAT 게이트웨이 |
| `samsungcloudplatformv2_security_group_security_group` | 보안 그룹 |
| `samsungcloudplatformv2_firewall_firewall_rule` | 방화벽 규칙 |
| `samsungcloudplatformv2_objectstorage_object_storage_bucket` | Object Storage 버킷 |
| `samsungcloudplatformv2_virtualserver_block_storage` | Block Storage 볼륨 |
| `samsungcloudplatformv2_loadbalancer_loadbalancer` | 로드 밸런서 |
| `samsungcloudplatformv2_dns_record` | DNS 레코드 |
| `samsungcloudplatformv2_iam_role` | IAM 역할 |
| `samsungcloudplatformv2_iam_policy` | IAM 정책 |

### ⚠️ SCP Provider v3.1.7 주요 제약사항

| 항목 | 제약 | 대응 방법 |
|------|------|-----------|
| **IGW 방화벽 사이즈** | exsmall = 최대 5룰. 초과 시 400 에러 (메시지 없음) | SCP 콘솔에서 `small` 이상으로 업그레이드 |
| **0.0.0.0/0 방화벽 금지** | IGW 방화벽 규칙에 와일드카드 CIDR 불가 | 구체적 공인 IP/CIDR 명시 |
| **LB API v1.2 Deprecated** | Terraform으로 LB 생성 시 ERROR 상태 반복 (2026-03-31 만료) | `enable_user_lb = false` + SCP 콘솔 수동 생성 |
| **서브넷 타입** | `GENERAL`만 지원 (`PUBLIC`/`PRIVATE` 미지원) | `type = "GENERAL"` |
| **IGW 타입** | `IGW`만 지원 (`PUBLIC` 미지원) | `type = "IGW"` |
| **서브넷 이름 길이** | 최대 20자 | 이름 설계 시 주의 |
| **GENERAL 서브넷 수** | VPC당 최대 3개 (dev 쿼터) | public + k8s + db = 3개 |
| **VM `state` 필드** | 누락 시 400 에러 | `state = "ACTIVE"` 필수 |
| **boot_volume size** | 8GB 배수만 허용, 최솟값 16GB | `size = 16` (최솟값) |
| **방화벽 룰 생성** | 병렬 생성 시 레이스 컨디션 가능 | `-parallelism=1` 권장 |
| **keypair import** | `terraform import` 미지원 → 이미 존재하면 409 | SCP 콘솔에서 삭제 후 apply |

---

## 4. GitOps 엔진: Argo CD

> **TL;DR** — Argo CD가 GitLab 저장소를 지속 감시하다가 변경이 생기면 클러스터에 자동 적용합니다. dev/staging은 자동 동기화, prod는 수동 승인이 필요합니다.

### App-of-Apps 패턴

`gitops-control-plane/argocd/apps/root-app.yaml`이 루트 앱으로 모든 ApplicationSet을 중앙 관리합니다. 실제 정의는 해당 파일을 참조하세요.

### Argo CD 동기화 전략

| 전략 | 설명 | 적용 환경 |
|------|------|-----------|
| **자동 동기화** | Git 변경 시 자동 적용 | dev |
| **자동 + 셀프힐** | 드리프트 자동 복구 | staging |
| **수동 동기화** | 명시적 승인 후 적용 | prod |

---

## 5. Policy-as-Code: OPA + Kyverno

> **TL;DR** — 정책은 두 겹으로 적용됩니다. **Layer 1**: CI/CD 단계에서 OPA/Conftest로 Terraform 플랜을 검증합니다. **Layer 2**: 클러스터 내 Kyverno Admission Webhook이 런타임에 비준수 리소스를 차단합니다.

### 이중 레이어 정책 아키텍처

```mermaid
flowchart TD
    PR["📝 Git PR 생성"] --> L1

    subgraph L1["Layer 1: 사전 검증 (CI/CD)"]
        CONF["OPA/Conftest<br/>Terraform plan 정책"]
        C1["태그 필수 규정"]
        C2["허용 리소스 타입"]
        C3["비용 임계값"]
        CONF --> C1 & C2 & C3
    end

    L1 -->|"PR Merge → Argo CD 동기화"| L2

    subgraph L2["Layer 2: 런타임 검증 (Admission)"]
        KYV["Kyverno<br/>Kubernetes Admission Webhook"]
        K1["컨테이너 보안 컨텍스트"]
        K2["리소스 요청/제한 필수"]
        K3["승인된 이미지 레지스트리"]
        K4["네트워크 정책 자동 생성"]
        KYV --> K1 & K2 & K3 & K4
    end

    L2 -->|"정책 통과 시만 배포"| DEPLOY(["✅ 배포 완료"])
    L2 -->|"정책 위반 시 차단"| BLOCK(["🚫 배포 차단"])
```

실제 정책 파일: [`policies/opa/`](../policies/opa/) 및 [`policies/kyverno/`](../policies/kyverno/)

---

## 6. 상태 파일 관리

> **TL;DR** — OpenTofu 상태 파일은 SCP Object Storage(S3 호환)에 암호화된 채로 저장됩니다. 환경별로 버킷이 분리되며, 동시 수정을 막기 위해 상태 잠금이 활성화됩니다.

### SCP Object Storage 백엔드

```hcl
# environments/backend.tf
terraform {
  backend "s3" {
    # SCP Object Storage는 S3 호환 API 제공
    endpoints = {
      s3 = "https://service.example-cloud.com"
    }
    bucket = "scp-gitops-tfstate-dev"
    key    = "dev/terraform.tfstate"
    region = "kr-west1"

    # SCP Object Storage 설정
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    force_path_style            = true

    # 암호화 설정
    encrypt        = true
    sse_algorithm  = "AES256"
    # kms_key_id = "scp-kms-key-id"  # SCP KMS 키 사용 시

    # 상태 잠금 (DynamoDB 호환 또는 SCP 자체 잠금)
    # dynamodb_table = "scp-tfstate-lock"  # DynamoDB 호환 사용 시
  }
}
```

### 상태 파일 버전 관리 전략

| 환경 | 버킷 | 경로 | 잠금 |
|------|------|------|------|
| dev | scp-gitops-tfstate-dev | dev/terraform.tfstate | 활성화 |
| staging | scp-gitops-tfstate-staging | staging/terraform.tfstate | 활성화 |
| prod | scp-gitops-tfstate-prod | prod/terraform.tfstate | 활성화 |

### 상태 파일 보호 정책

- 버킷 버전 관리 활성화 (30일 보관)
- 서버 측 암호화 (SCP KMS)
- 버킷 정책으로 접근 제한
- MFA Delete 활성화 (프로덕션)

---

## 7. AIOps 통합

> **TL;DR** — GitHub Actions가 6시간마다 `tofu plan`을 실행해 실제 인프라가 코드와 달라졌는지(드리프트) 자동 감지합니다. 드리프트가 발견되면 PR을 자동 생성합니다.

### AIOps 기능 로드맵

| 기능 | 상태 | 설명 |
|------|------|------|
| 드리프트 감지 | ✅ 구현 | 정기 플랜으로 변경 감지 |
| 자동 PR 생성 | ✅ 구현 | 드리프트 시 PR 자동 생성 |
| 비용 최적화 제안 | 🚧 개발 중 | Infracost 연동 |
| 이상 감지 | 📋 계획 | ML 기반 이상 패턴 탐지 |
| 자동 롤백 | 📋 계획 | 이상 감지 시 자동 롤백 |
| 용량 예측 | 📋 계획 | 트래픽 기반 스케일 예측 |

---

## 8. WebAssembly 런타임 통합 (📋 계획 단계 — 미구현)

> **⚠️ 이 섹션은 아직 구현되지 않은 로드맵 항목입니다.** 현재 환경에는 배포되어 있지 않습니다. 상세 계획: [docs/ROADMAP.md](./ROADMAP.md)

### Wasm 사용 사례

- **정책 실행**: OPA 정책을 Wasm으로 컴파일하여 엣지에서 실행
- **서버리스 워크로드**: 경량 함수 실행 (< 1ms 시작 시간)
- **보안 격리**: 서드파티 코드 안전한 실행

---

## 9. 대안 도구 비교

> **TL;DR** — SCP 환경에서는 OpenTofu + samsungcloudplatformv2가 유일한 실용적 선택입니다. Crossplane은 SCP Provider가 없고, Terraform Controller는 별도 Flux 컨트롤 플레인이 필요해 복잡도가 높습니다.

### OpenTofu vs Crossplane vs Terraform Controller

| 기준 | OpenTofu | Crossplane | TF Controller |
|------|----------|------------|---------------|
| **SCP 지원** | ✅ samsungcloudplatformv2 v3.1.7 | ⚠️ 미지원 | ✅ (Terraform 기반) |
| **GitOps 통합** | ⚠️ 추가 설정 필요 | ✅ 네이티브 | ✅ Flux 기반 |
| **학습 곡선** | 낮음 | 높음 | 중간 |
| **상태 관리** | 자체 관리 | K8s etcd | 자체 관리 |
| **드리프트 감지** | 수동/CI 설정 | 자동 | 자동 |
| **권장** | ✅ **현재 선택** | ❌ SCP 미지원 | ⚠️ 추후 검토 |

### 결론

SCP 환경에서는 **OpenTofu + samsungcloudplatformv2 v3.1.7**이 가장 성숙하고 지원이 풍부한 선택입니다. Crossplane은 SCP Provider가 없어 현재는 적용 불가하며, Terraform Controller는 Flux 기반으로 별도 컨트롤 플레인이 필요해 복잡도가 증가합니다.

---

## 10. SKE 노드 풀 아키텍처

> **TL;DR** — 클러스터는 워크로드 종류별로 노드 풀을 분리합니다. 시스템 컴포넌트, 앱, 모니터링(SigNoz), AI Agent, 배치 작업이 각각 독립된 풀에서 실행됩니다.

각 환경의 SKE 클러스터는 워크로드 특성에 따라 **다중 노드 풀**로 구성됩니다.
상세 설계는 [`docs/node-pool-design.md`](./node-pool-design.md)를 참조하세요.

### 노드 풀 구성 요약

| 풀명 | 역할 | Dev | Staging | Prod |
|------|------|-----|---------|------|
| `system-pool` | Argo CD, OpenBao, Umami, CNPG Operator | 1×s1v4m8 | 2×s1v4m8 | 3×s1v8m16 |
| `app-pool` | CNPG PostgreSQL, 앱 워크로드 (오토스케일) | 1×s1v4m8 | 2×s1v8m16 | 3×s1v8m16 |
| `signoz-pool` | ClickHouse, SigNoz (관측성) | 1×s1v4m8 | 1×s1v8m16 | 2×s1v8m16 |
| `ai-pool` | LangGraph AI Agent (오토스케일) | — | 1×s1v8m16 | 2×s1v8m16 |
| `batch-pool` | 대용량 배치 처리 (scale-to-zero) | — | — | 0~5×s1v16m32 |

### 워크로드 격리 방식

- `system-pool`: taint `node-role=system:NoSchedule`
- `signoz-pool`: taint `workload-type=monitoring:NoSchedule`
- `ai-pool`: taint `workload-type=ai:NoSchedule`
- `batch-pool`: taint `workload-type=batch:NoSchedule`
- `app-pool`: taint 없음 (기본 풀)

SCP 노드 스펙 형식: `s1v{vCore}m{GB}` (예: `s1v4m8` = 4vCore 8GB RAM)

---

## 관련 문서

| 문서 | 내용 |
|------|------|
| [PROVISIONING.md](./PROVISIONING.md) | 환경 구축 단계별 절차 |
| [NETWORK.md](./NETWORK.md) | 서브넷·방화벽·Squid 프록시 상세 설계 |
| [node-pool-design.md](./node-pool-design.md) | SKE 노드 풀 설계 원칙 및 워크로드 배치 |

---

[상위 문서로 돌아가기 → README.md](../README.md)

> 마지막 업데이트: 2026-03-09
