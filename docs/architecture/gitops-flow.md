# GitOps 워크플로우

> 개발자 코드 변경에서 SCP Kubernetes 클러스터 배포까지의 전 과정

---

## 목차

1. [GitOps 전체 흐름](#1-gitops-전체-흐름)
2. [IaC 변경 워크플로우](#2-iac-변경-워크플로우)
3. [애플리케이션 배포 워크플로우](#3-애플리케이션-배포-워크플로우)
4. [Argo CD 동기화 상세](#4-argo-cd-동기화-상세)
5. [브랜치 전략](#5-브랜치-전략)
6. [드리프트 감지 및 자동 복구](#6-드리프트-감지-및-자동-복구)

---

## 1. GitOps 전체 흐름

```mermaid
flowchart TD
    DEV["개발자<br/>코드 변경"]

    subgraph GIT["Git 레이어"]
        FEAT["feature/* 브랜치"]
        PR["Pull Request"]
        MAIN["main 브랜치"]
    end

    subgraph CI["CI/CD 레이어 (GitHub Actions)"]
        VAL["terraform-validate<br/>fmt → validate → tflint → checkov"]
        POL["policy-check<br/>OPA → Kyverno → Conftest"]
        SYNC_CI["gitops-sync<br/>GitLab 저장소 동기화"]
    end

    subgraph GITOPS["GitOps 레이어"]
        ARGO_DEV2["Argo CD — DEV<br/>Auto-Sync"]
        ARGO_STG["Argo CD — STAGING<br/>Auto-Sync + Self-Heal"]
        ARGO_PRD["Argo CD — PROD<br/>수동 승인 필요"]
    end

    subgraph K8S["Kubernetes 레이어 (SKE)"]
        DEPLOY_DEV["DEV 클러스터 배포"]
        DEPLOY_STG["STAGING 클러스터 배포"]
        DEPLOY_PRD["PROD 클러스터 배포"]
    end

    DEV --> FEAT --> PR
    PR --> VAL & POL
    VAL & POL -->|"모든 검사 통과"| MAIN
    MAIN --> SYNC_CI
    SYNC_CI -->|"자동"| ARGO_DEV2 --> DEPLOY_DEV
    SYNC_CI -->|"자동 + 셀프힐"| ARGO_STG --> DEPLOY_STG
    SYNC_CI -->|"수동 승인 후"| ARGO_PRD --> DEPLOY_PRD
```

---

## 2. IaC 변경 워크플로우

인프라(OpenTofu) 변경은 애플리케이션 배포와 별도로 관리됩니다.

```mermaid
sequenceDiagram
    actor DEV2 as 개발자
    participant GIT2 as GitHub
    participant CI2 as GitHub Actions
    participant TF as OpenTofu
    participant SCP2 as SCP 인프라

    DEV2->>GIT2: feature/* 브랜치에 .tf 파일 변경
    DEV2->>GIT2: Pull Request 생성

    GIT2->>CI2: terraform-validate 워크플로우 트리거

    CI2->>CI2: tofu fmt --check
    CI2->>CI2: tofu validate
    CI2->>CI2: tflint --recursive
    CI2->>CI2: checkov --framework terraform

    CI2->>CI2: policy-check 워크플로우 트리거
    CI2->>CI2: opa test policies/opa/
    CI2->>CI2: conftest test --policy policies/conftest/

    CI2-->>GIT2: 검사 결과 PR에 코멘트

    GIT2-->>DEV2: 리뷰어 승인 요청
    DEV2->>GIT2: PR Merge (main)

    Note over DEV2,SCP2: 인프라 apply는 수동으로 실행
    DEV2->>TF: tofu plan -var-file=dev.tfvars
    DEV2->>TF: tofu apply -parallelism=1
    TF->>SCP2: SCP API 호출 (HMAC 서명)
    SCP2-->>TF: 리소스 생성/변경
    TF->>TF: tfstate → SCP Object Storage 저장
```

### IaC 검증 단계 상세

| 단계 | 도구 | 확인 항목 |
|------|------|-----------|
| 포맷 | `tofu fmt` | HCL 코드 스타일 통일 |
| 문법 | `tofu validate` | Provider 스키마 정합성 |
| 린팅 | `tflint` | 모범 사례, 미사용 변수 |
| 보안 | `checkov` | 암호화, 퍼블릭 노출 여부 |
| 정책 | `opa test` | 리전, 태그, 보안 정책 |
| IaC 정책 | `conftest` | Terraform 플랜 규정 준수 |

---

## 3. 애플리케이션 배포 워크플로우

Kustomize 오버레이 기반 환경별 앱 배포 흐름입니다.

```mermaid
graph TD
    subgraph SRC2["소스 (GitHub Template)"]
        BASE["app-manifests/base/<br/>공통 Kubernetes 리소스"]
        OVL_DEV["overlays/dev/<br/>이미지: 1.0.0-dev.1"]
        OVL_STG["overlays/staging/<br/>이미지: 1.0.0-rc.1"]
        OVL_PRD["overlays/prod/<br/>이미지: 1.0.0"]
        BASE --> OVL_DEV & OVL_STG & OVL_PRD
    end

    subgraph GL2["GitLab (환경별 GitOps 소스)"]
        GL_DEV2["git.example.com/dev<br/>auto-sync"]
        GL_STG2["git.example.com/staging<br/>auto-sync"]
        GL_PRD2["git.example.com/prod<br/>manual-sync"]
    end

    subgraph ARGO2["Argo CD (App-of-Apps)"]
        ROOT["root-app.yaml<br/>최상위 앱"]
        APPSET["ApplicationSet<br/>환경별 앱 자동 생성"]
        ROOT --> APPSET
    end

    OVL_DEV -->|"동기화"| GL_DEV2
    OVL_STG -->|"동기화"| GL_STG2
    OVL_PRD -->|"동기화"| GL_PRD2

    GL_DEV2 --> ARGO2
    GL_STG2 --> ARGO2
    GL_PRD2 --> ARGO2

    ARGO2 -->|"Kustomize 빌드"| ADMIT["Kyverno Admission<br/>정책 검증"]
    ADMIT -->|"통과"| K8S2["K8s 리소스 적용"]
    ADMIT -->|"거부"| BLOCK["배포 차단"]
```

### 이미지 태그 전략

| 환경 | 태그 형식 | 예시 | 특징 |
|------|----------|------|------|
| dev | `{version}-dev.{n}` | `1.0.0-dev.1` | floating 태그 금지 |
| staging | `{version}-rc.{n}` | `1.0.0-rc.1` | 릴리스 후보 |
| prod | `{version}` | `1.0.0` | 시맨틱 버전 고정 |

> **주의**: `latest` 태그는 Kyverno 정책으로 배포가 차단됩니다. 모든 이미지는 `registry.example.com`에서 가져와야 합니다.

---

## 4. Argo CD 동기화 상세

### App-of-Apps 패턴

```mermaid
graph TD
    ROOT2["root-app.yaml<br/>(최상위 Argo CD Application)"]

    subgraph INFRA_APPS["인프라 앱"]
        KYVERNO2["kyverno Application"]
        CERT2["cert-manager Application"]
        OB2["openbao Application"]
        ES2["external-secrets Application"]
        ISTIO2["istio Application"]
    end

    subgraph OBS_APPS["관측성 앱"]
        SIGNOZ3["signoz Application"]
    end

    subgraph BIZ_APPS["비즈니스 앱"]
        APPSET2["ApplicationSet<br/>app-manifests/ 기반 자동 생성"]
        APP_DEV["dev 앱들"]
        APP_STG["staging 앱들"]
        APP_PRD["prod 앱들"]
        APPSET2 --> APP_DEV & APP_STG & APP_PRD
    end

    ROOT2 --> INFRA_APPS
    ROOT2 --> OBS_APPS
    ROOT2 --> BIZ_APPS
```

### 환경별 동기화 정책

| 환경 | 자동 동기화 | Self-Heal | Prune | 승인 |
|------|-----------|-----------|-------|------|
| dev | 있음 | 없음 | 있음 | 불필요 |
| staging | 있음 | 있음 | 있음 | 불필요 |
| prod | 없음 | 없음 | 없음 | 필수 |

### Argo CD 동기화 흐름

```mermaid
sequenceDiagram
    participant GL3 as GitLab
    participant ARGO3 as Argo CD
    participant KYV3 as Kyverno
    participant K8S3 as Kubernetes API

    loop 3분마다 폴링
        ARGO3->>GL3: 매니페스트 변경 확인
        GL3-->>ARGO3: 변경된 리소스 목록
    end

    ARGO3->>ARGO3: Kustomize 빌드 (오버레이 적용)
    ARGO3->>K8S3: 리소스 apply 요청
    K8S3->>KYV3: Admission Webhook 호출
    KYV3->>KYV3: 정책 검사 (10개 ClusterPolicy)
    alt 정책 통과
        KYV3-->>K8S3: 허용
        K8S3-->>ARGO3: 동기화 완료
        ARGO3-->>ARGO3: 상태: Synced / Healthy
    else 정책 위반
        KYV3-->>K8S3: 거부 (이유 포함)
        K8S3-->>ARGO3: 오류 반환
        ARGO3-->>ARGO3: 상태: SyncFailed
    end
```

---

## 5. 브랜치 전략

```mermaid
gitGraph
    commit id: "초기 설정"

    branch feature/vpc-update
    checkout feature/vpc-update
    commit id: "VPC CIDR 변경"
    commit id: "보안그룹 추가"

    checkout main
    merge feature/vpc-update id: "PR #N merge"

    branch feature/app-deploy
    checkout feature/app-deploy
    commit id: "앱 이미지 업데이트"

    checkout main
    merge feature/app-deploy id: "PR #M merge"

    commit id: "v1.0.0-rc.1" tag: "staging 배포"
    commit id: "v1.0.0" tag: "prod 배포"
```

### 브랜치 규칙

| 브랜치 | 용도 | 보호 규칙 | 배포 트리거 |
|--------|------|-----------|-------------|
| `main` | 메인 통합 브랜치 | PR + 검사 통과 필수 | dev 자동 배포 |
| `feature/*` | 기능 개발 | — | CI 검사만 |
| `v*.*.*-rc.*` | 릴리스 후보 | 태그 생성 | staging 배포 |
| `v*.*.*` | 프로덕션 릴리스 | 태그 생성 | prod 배포 (수동 승인) |

---

## 6. 드리프트 감지 및 자동 복구

실제 인프라가 Git 코드와 달라진 상태(드리프트)를 자동으로 감지합니다.

```mermaid
flowchart TD
    CRON["GitHub Actions CronJob<br/>평일 KST 09:00 (UTC 00:00)"]
    PLAN["tofu plan<br/>실행 (변경사항 없어야 정상)"]
    DIFF{드리프트 감지?}
    PR_AUTO["자동 PR 생성<br/>'fix: 드리프트 감지 — {리소스명}'"]
    NOTIFY["슬랙/이메일 알림"]
    NOOP["정상 — 아무것도 하지 않음"]

    CRON --> PLAN --> DIFF
    DIFF -->|"변경 있음"| PR_AUTO --> NOTIFY
    DIFF -->|"변경 없음"| NOOP
```

### 드리프트 감지 대상

| 감지 유형 | 예시 | 대응 |
|----------|------|------|
| 설정 드리프트 | 누군가 콘솔에서 보안그룹 변경 | 자동 PR 생성 |
| 리소스 삭제 | 실수로 VM 삭제 | 자동 PR 생성 |
| 태그 누락 | 필수 태그 제거 | 자동 PR 생성 |
| Argo CD 드리프트 | Git과 클러스터 상태 불일치 | staging은 Self-Heal 자동 복구 |

---

## 관련 문서

- [overview.md](./overview.md) — 전체 아키텍처 개요
- [security-architecture.md](./security-architecture.md) — CI/CD 보안 게이트 상세
- [docs/ARCHITECTURE.md](../ARCHITECTURE.md) — Argo CD 설정, App-of-Apps 패턴
- [docs/PROVISIONING.md](../PROVISIONING.md) — 환경 구축 단계별 절차
