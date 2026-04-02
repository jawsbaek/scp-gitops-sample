# Tekton / Argo Events PoC 계획

> 작성일: 2026-03-10

---

## 목차

1. [현재 CI/CD 파이프라인 분석](#1-현재-cicd-파이프라인-분석)
2. [Tekton 도입 이점 / 단점](#2-tekton-도입-이점--단점)
3. [Argo Events 트리거 설계](#3-argo-events-트리거-설계)
4. [SCP 환경 PoC 단계별 계획](#4-scp-환경-poc-단계별-계획)
5. [의사결정 매트릭스](#5-의사결정-매트릭스)

---

## 1. 현재 CI/CD 파이프라인 분석

### 1.1 현재 아키텍처

```mermaid
graph LR
    DEV["개발자\nPush"] --> GL["GitLab\n(git.example.com)"]
    GL --> GHA["GitHub Actions\n(.github/workflows/)"]
    GHA -->|"validate"| TF["Terraform\n검증·플랜"]
    GHA -->|"policy-check"| OPA["OPA/Conftest\n정책 검사"]
    GHA -->|"security-scan"| SEC["보안 스캔"]
    TF --> ARGOCD["Argo CD\n(자동 동기화)"]
    ARGOCD --> SCP["SCP SKE\n(dev/staging/prod)"]
```

### 1.2 현재 파이프라인 파일 목록

| 파일 | 역할 | 트리거 |
|------|------|--------|
| `.github/workflows/terraform-validate.yaml` | IaC 검증 + 플랜 | PR, Push |
| `.github/workflows/policy-check.yaml` | OPA/Conftest 정책 | PR |
| `.github/workflows/security-scan.yaml` | 보안 취약점 스캔 | PR, Schedule |
| `.github/workflows/drift-detection.yaml` | IaC Drift 감지 | Cron (평일 KST 09:00) |

### 1.3 현재 파이프라인 한계

| 한계 | 설명 | 영향도 |
|------|------|--------|
| GitHub Actions 의존성 | SCP 온프레미스 환경에 외부 CI 의존 | 🔴 높음 |
| GitLab ↔ GitHub 이중 관리 | 소스는 GitLab, CI는 GitHub | 🟡 중간 |
| 재사용성 부족 | 파이프라인 컴포넌트 재사용 어려움 | 🟡 중간 |
| K8s 네이티브 아님 | 컨테이너 실행 환경 표준화 미흡 | 🟢 낮음 |

---

## 2. Tekton 도입 이점 / 단점

### 2.1 이점

```mermaid
mindmap
    root((Tekton\n이점))
        K8s 네이티브
            CRD 기반 파이프라인
            재시작·스케줄링 K8s 표준
            RBAC 통합
        완전 자체 호스팅
            GitLab 직접 연동
            SCP 내부망 완결
            GitHub Actions 의존 제거
        재사용성
            Task 라이브러리화
            Tekton Hub 참조
            멀티 환경 파라미터화
        보안 강화
            Workspaces (비밀 격리)
            ServiceAccount 세분화
            이미지 서명 검증 (Tekton Chains)
```

| 이점 | 세부 내용 |
|------|---------|
| **K8s 네이티브** | Pipeline, Task, PipelineRun이 K8s CRD로 관리 → GitOps 원칙 적용 가능 |
| **SCP 완결** | GitHub Actions 없이 SCP 내부망에서 CI/CD 완결 |
| **Tekton Chains** | 빌드 결과물 SLSA Level 2 서명 (공급망 보안) |
| **재사용 Task** | `git-clone`, `kaniko`, `helm-upgrade` 등 표준 Task 재사용 |
| **확장성** | 파이프라인 병렬 실행, 조건부 분기, 최종 단계(Finally) 지원 |

### 2.2 단점

| 단점 | 세부 내용 | 완화 방안 |
|------|---------|---------|
| **운영 복잡도 증가** | 새로운 CRD 10여 종 관리 필요 | Tekton Dashboard + Argo CD 관리 |
| **학습 곡선** | GitHub Actions 대비 YAML 복잡 | Tekton Catalog 활용 |
| **디버깅 어려움** | 로그 분산 (Pod 단위) | Tekton Dashboard 중앙화 |
| **마이그레이션 비용** | 기존 워크플로우 재작성 필요 | 병행 운영 후 점진적 전환 |

---

## 3. Argo Events 트리거 설계

### 3.1 아키텍처 개요

```mermaid
graph TD
    GL2["GitLab\n(git.example.com)"] -->|"Webhook"| ES["EventSource\n(GitLab)"]

    subgraph ARGO_EVENTS["Argo Events (argo-events namespace)"]
        ES --> EB["EventBus\n(NATS Jetstream)"]
        EB --> SEN["Sensor\n(트리거 조건 평가)"]
    end

    subgraph TRIGGERS["트리거 대상"]
        SEN -->|"feature/* push"| WF1["Argo Workflow\n(CI: lint·test·build)"]
        SEN -->|"main merge"| WF2["Argo Workflow\n(CD: dev 배포)"]
        SEN -->|"v*.*.*-rc.* tag"| WF3["Argo Workflow\n(CD: staging 배포)"]
        SEN -->|"v*.*.* tag"| WF4["Tekton PipelineRun\n(CD: prod 승인 요청)"]
    end

    WF1 --> HARBOR["registry.example.com\n(이미지 빌드·푸시)"]
    WF2 --> ARGOCD2["Argo CD\n(dev 자동 동기화)"]
    WF3 --> ARGOCD3["Argo CD\n(staging 자동 동기화)"]
    WF4 --> SLACK["Slack/PagerDuty\n(승인 요청)"]
    SLACK -->|"승인"| ARGOCD4["Argo CD\n(prod 수동 동기화)"]
```

### 3.2 GitLab Webhook EventSource

```yaml
# cluster-services/argo-events/eventsource-gitlab.yaml
apiVersion: argoproj.io/v1alpha1
kind: EventSource
metadata:
  name: gitlab
  namespace: argo-events
spec:
  gitlab:
    scp-gitops:
      projectID: "42"  # SCP GitLab 프로젝트 ID
      gitlabBaseURL: "https://git.example.com"
      accessToken:
        name: gitlab-access-token
        key: token
      enableSSLVerification: true
      events:
        - PushEvents
        - TagPushEvents
        - MergeRequestsEvents
      webhook:
        endpoint: /gitlab-scp-gitops
        port: "12000"
```

### 3.3 Sensor 트리거 예시

```yaml
# cluster-services/argo-events/sensor-gitops.yaml
apiVersion: argoproj.io/v1alpha1
kind: Sensor
metadata:
  name: gitops-sensor
  namespace: argo-events
spec:
  dependencies:
    - name: gitlab-push
      eventSourceName: gitlab
      eventName: scp-gitops

  triggers:
    # feature/* 브랜치 → CI 파이프라인
    - template:
        name: ci-pipeline
        conditions: "gitlab-push"
        argoWorkflow:
          group: argoproj.io
          version: v1alpha1
          resource: workflows
          operation: create
          source:
            resource:
              apiVersion: argoproj.io/v1alpha1
              kind: Workflow
              metadata:
                generateName: ci-
                namespace: argo-events
              spec:
                workflowTemplateRef:
                  name: ci-pipeline-template

    # v*.*.* 태그 → prod 배포 승인 요청
    - template:
        name: prod-deploy-request
        conditions: "gitlab-push"
        http:
          url: "https://service.example.internal/webhooks/prod-deploy"
          method: POST
          payload:
            - src:
                dependencyName: gitlab-push
                dataKey: body.ref
              dest: ref
```

---

## 4. SCP 환경 PoC 단계별 계획

### 4.1 Phase 1: 기반 설치 (2026-Q2)

**목표**: SCP dev 환경에 Tekton + Argo Events 기본 설치 및 검증

```mermaid
gantt
    title Phase 1 — 기반 설치 (4주)
    dateFormat  YYYY-MM-DD
    section 인프라
    SKE dev 네임스페이스 생성    :2026-04-01, 3d
    Tekton Pipelines 설치        :2026-04-04, 3d
    Argo Events 설치             :2026-04-07, 3d
    section 검증
    Hello World Pipeline 실행    :2026-04-10, 2d
    GitLab Webhook 연동 테스트   :2026-04-12, 3d
    보안 정책 준수 확인          :2026-04-15, 2d
```

**산출물**:
- `cluster-services/tekton/` Kustomize 구성
- `cluster-services/argo-events/` 기본 EventSource/Sensor
- 설치 검증 리포트

**주요 작업**:
```bash
# harbor 이미지 미러링 (Tekton)
TEKTON_VERSION=v0.62.0
crane copy gcr.io/tekton-releases/github.com/tektoncd/pipeline/cmd/controller:${TEKTON_VERSION} \
  registry.example.com/tekton/controller:${TEKTON_VERSION}

# Tekton 설치 (Kustomize)
kubectl apply -k cluster-services/tekton/

# Argo Events 설치
kubectl apply -k cluster-services/argo-events/
```

### 4.2 Phase 2: CI 파이프라인 구축 (2026-Q3)

**목표**: IaC 검증 + 이미지 빌드 파이프라인을 Tekton으로 구현

**Tekton Task 목록**:

| Task 이름 | 역할 | 기반 이미지 |
|-----------|------|------------|
| `git-clone` | 소스 체크아웃 | registry.example.com/tekton-catalog/git-clone |
| `tofu-validate` | OpenTofu 검증 | registry.example.com/opentofu/opentofu:1.8.8 |
| `conftest-check` | OPA 정책 검사 | registry.example.com/open-policy-agent/conftest |
| `kaniko-build` | 컨테이너 이미지 빌드 | registry.example.com/kaniko/executor |
| `cosign-sign` | 이미지 서명 (SLSA) | registry.example.com/sigstore/cosign |

### 4.3 Phase 3: CD 파이프라인 통합 (2026-Q4)

**목표**: GitLab Webhook → Argo Events → Tekton → Argo CD 전체 흐름 완성

```mermaid
sequenceDiagram
    actor DEV as 개발자
    participant GL3 as GitLab
    participant AE as Argo Events
    participant TEK as Tekton
    participant HARBOR as registry.example.com
    participant ARGOCD5 as Argo CD

    DEV->>GL3: git push feature/new-service
    GL3->>AE: Webhook (PushEvent)
    AE->>TEK: PipelineRun 생성
    TEK->>TEK: tofu-validate → conftest → kaniko-build
    TEK->>HARBOR: 이미지 푸시 (cosign 서명)
    TEK->>GL3: MR 상태 업데이트 (CI 통과)
    DEV->>GL3: Merge to main
    GL3->>AE: MergeRequest 이벤트
    AE->>ARGOCD5: App Sync 트리거
    ARGOCD5->>SCP: K8s 리소스 배포
```

---

## 5. 의사결정 매트릭스

### 5.1 GitHub Actions vs Tekton 최종 비교

| 기준 | GitHub Actions (현재) | Tekton (목표) | 가중치 |
|------|:---:|:---:|:---:|
| SCP 내부망 완결성 | 🔴 외부 의존 | ✅ 완전 내부 | 30% |
| GitLab 직접 연동 | 🟡 간접 | ✅ 직접 | 20% |
| K8s 네이티브 | ❌ | ✅ | 20% |
| 운영 복잡도 | ✅ 낮음 | 🟡 중간 | 15% |
| 재사용성 | 🟡 중간 | ✅ 높음 | 15% |
| **종합 점수** | **40점** | **85점** | — |

### 5.2 권고사항

> **결론**: Tekton + Argo Events 도입을 권고합니다.
> - Phase 1 (2026-Q2): dev 환경 PoC 시작
> - 기존 GitHub Actions는 Phase 3 완료까지 병행 유지
> - 전면 전환: 2027-Q1 목표

---

## 관련 문서

- [docs/ROADMAP.md](../ROADMAP.md) — 전체 로드맵
- [docs/BRANCHING.md](../BRANCHING.md) — 브랜치 전략 (CI/CD 트리거 기준)
- [.github/workflows/](../../.github/workflows/) — 현재 CI/CD 파이프라인
