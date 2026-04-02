# CI/CD 워크플로우 가이드

SCP GitOps 프로젝트의 GitHub Actions 워크플로우 문서입니다.

---

## 전체 CI/CD 파이프라인 다이어그램

```mermaid
flowchart TD
    PR[PR 생성\nfeature/* → main] --> TFV[terraform-validate.yaml\nTerraform 검증]
    PR --> PCH[policy-check.yaml\n정책 검증]

    TFV --> DC1[변경 파일 감지]
    DC1 --> FMT[포맷 검사\ntofu fmt]
    FMT --> LINT[TFLint 코드 품질]
    FMT --> TOFU[OpenTofu validate]
    TOFU --> SEC[보안 스캔\nCheckov + tfsec]

    PCH --> DC2[경로별 변경 감지]
    DC2 -->|infra/policy 변경| OPA[OPA 정책 테스트]
    DC2 -->|gitops/policy 변경| KYV[Kyverno 정책 검증]
    DC2 -->|infra/policy 변경| CNF[Conftest 플랜 체크]
    OPA & KYV & CNF --> SUM[정책 검사 요약\nPR 코멘트]

    MERGE[main 머지] -->|태그 v*.*.*-rc.*| STAG[GitOps 동기화\nstaging 환경]
    MERGE -->|태그 v*.*.*| PROD[GitOps 동기화\nprod 환경]
    MANUAL[수동 트리거\nworkflow_dispatch] --> SYNC[GitOps 동기화\n선택 환경]

    SCHEDULE[정기 스케줄\n평일 KST 09:00] --> DRIFT[드리프트 감지\ndev/staging/prod 전체]
    DRIFT -->|드리프트 발견| ISSUE[GitHub 이슈 자동 생성\n+ Slack 알림]

    style PR fill:#4A90D9,color:#fff
    style MERGE fill:#4A90D9,color:#fff
    style MANUAL fill:#7B68EE,color:#fff
    style SCHEDULE fill:#7B68EE,color:#fff
    style ISSUE fill:#E74C3C,color:#fff
    style SUM fill:#27AE60,color:#fff
```

---

## 워크플로우 파일 목록

| 파일 | 이름 | 트리거 | 목적 |
|------|------|--------|------|
| `terraform-validate.yaml` | Terraform 검증 | PR → main (`environments/**`, `modules/**` 변경 시) | IaC 코드 품질·보안·유효성 검사 |
| `policy-check.yaml` | 정책 검증 | PR → main (인프라·정책·GitOps 경로 변경 시) | OPA/Kyverno/Conftest 정책 종합 검사 |
| `gitops-sync.yaml` | GitOps 동기화 | 태그 push (`v*.*.*`, `v*.*.*-rc.*`) + `workflow_dispatch` | Argo CD 동기화 및 드리프트 감지 |

> **참고**: `gitops-sync.yaml`의 schedule 트리거(드리프트 감지)는 현재 주석 처리되어 있습니다.
> SCP 인프라 연동이 완료되면 파일 상단 주석을 해제하세요.

---

## 워크플로우별 상세 설명

### 1. `terraform-validate.yaml` — Terraform 검증

**트리거**: `environments/**` 또는 `modules/**` 변경을 포함하는 PR

**실행 순서**:

```
detect-changes
    └─ infra_changed == true 인 경우에만:
        ├─ fmt-check        (tofu fmt -recursive -check)
        ├─ tflint           (fmt-check 통과 후)
        ├─ opentofu-validate (fmt-check 통과 후)
        └─ security-scan    (opentofu-validate 통과 후)
```

| 잡 | 도구 | 주요 동작 |
|----|------|-----------|
| `detect-changes` | dorny/paths-filter | environments/modules 경로 변경 감지 |
| `fmt-check` | `tofu fmt` | HCL 포맷 검사, 실패 시 PR 코멘트 |
| `tflint` | TFLint v0.55.0 | 코드 품질·안티패턴 검사 (error 이상만 실패) |
| `opentofu-validate` | OpenTofu 1.11.5 | `tofu validate` 구문 유효성 검사 |
| `security-scan` | Checkov + tfsec | 보안 취약점 스캔, SARIF → GitHub Security 탭 업로드 |

**concurrency**: 동일 PR에서 중복 실행 방지 (`cancel-in-progress: true`)

---

### 2. `policy-check.yaml` — 정책 검증

**트리거**: `environments/**`, `modules/**`, `policies/**`, `app-manifests/**`, `cluster-services/**`, `gitops-control-plane/**` 변경을 포함하는 PR

**실행 순서**:

```
detect-changes + set-env (병렬)
    ├─ opa-test        (infra 또는 policy 변경 시)
    ├─ kyverno-validate (gitops 또는 policy 변경 시)
    ├─ conftest-check  (infra 또는 policy 변경 시)
    └─ policy-summary  (항상 실행, 위 3개 결과 취합)
```

| 잡 | 도구 | 주요 동작 |
|----|------|-----------|
| `detect-changes` | dorny/paths-filter | infra/policy/gitops 경로별 분류 |
| `set-env` | bash | PR 대상 브랜치 → 환경 매핑 (main→prod, 그 외→dev) |
| `opa-test` | OPA 0.66.0 | Rego 문법 검사 + 단위 테스트, 결과 PR 코멘트 |
| `kyverno-validate` | Kyverno v1.17.1 | ClusterPolicy → 앱 매니페스트 적용 검증 |
| `conftest-check` | Conftest 0.58.0 | tofu plan JSON → Rego 정책 체크 (region/tags/security) |
| `policy-summary` | github-script | 3개 검사 결과 통합 요약 PR 코멘트 |

**concurrency**: 동일 PR에서 중복 실행 방지

---

### 3. `gitops-sync.yaml` — GitOps 동기화

**트리거**:
- `workflow_dispatch`: 수동 실행 (환경 선택, 강제 동기화 옵션)
- `push` (태그): `v*.*.*-rc.*` → staging, `v*.*.*` → prod
- `schedule` (비활성): 평일 KST 09:00 → 드리프트 감지

**배포 태그 전략**:

| 태그 형식 | 배포 환경 | 예시 |
|-----------|-----------|------|
| `v*.*.*-rc.*` | staging | `v1.2.0-rc.1` |
| `v*.*.*` | prod | `v1.2.0` |
| 브랜치 push (main 포함) | 없음 (스킵) | - |

**잡 구성**:

| 잡 | 조건 | 주요 동작 |
|----|------|-----------|
| `detect-changes` | push 이벤트 | environments/modules/app-manifests 변경 감지 |
| `compute-matrix` | push 또는 dispatch | 태그 패턴으로 배포 환경 결정 |
| `argocd-sync` | matrix 환경별 병렬 | Argo CD CLI 설치·체크섬 검증·로그인·동기화·대기 |
| `drift-detect` | schedule 이벤트 | 전 환경 OutOfSync 앱 탐지, 이슈/Slack 알림 |
| `notify-sync-result` | 동기화 완료 후 | 성공/실패 Slack 알림 |

---

## 워크플로우 간 의존 관계

```mermaid
graph LR
    A[PR 생성] -->|병렬 실행| B[terraform-validate]
    A -->|병렬 실행| C[policy-check]
    B & C -->|모두 통과 후| D[PR 머지 승인 가능]
    D --> E[main 머지]
    E -->|태그 생성| F[gitops-sync]
    F -->|수동 dispatch| G[긴급 동기화]
```

- `terraform-validate`와 `policy-check`는 PR에서 **독립적으로 병렬 실행**
- `gitops-sync`는 PR 검사와 **무관하게** 태그 push 또는 수동으로 트리거
- PR 필수 상태 체크: `terraform-validate` + `policy-check` (브랜치 보호 규칙으로 설정 권장)

---

## 시크릿 변수 목록

GitHub Repository Settings > Secrets and variables > Actions 에서 설정합니다.

### 환경별 시크릿 (dev / staging / prod)

| 시크릿명 | 환경 | 용도 |
|---------|------|------|
| `SCP_ACCESS_KEY_DEV` | dev | SCP Provider 인증 Access Key |
| `SCP_SECRET_KEY_DEV` | dev | SCP Provider 인증 Secret Key |
| `SCP_ACCESS_KEY_STAGING` | staging | SCP Provider 인증 Access Key |
| `SCP_SECRET_KEY_STAGING` | staging | SCP Provider 인증 Secret Key |
| `SCP_ACCESS_KEY_PROD` | prod | SCP Provider 인증 Access Key |
| `SCP_SECRET_KEY_PROD` | prod | SCP Provider 인증 Secret Key |
| `ARGOCD_AUTH_TOKEN_DEV` | dev | Argo CD API 인증 토큰 |
| `ARGOCD_AUTH_TOKEN_STAGING` | staging | Argo CD API 인증 토큰 |
| `ARGOCD_AUTH_TOKEN_PROD` | prod | Argo CD API 인증 토큰 |

### 공통 시크릿

| 시크릿명 | 용도 |
|---------|------|
| `SCP_PROJECT_ID` | SCP 프로젝트 ID |
| `ARGOCD_SERVER` | Argo CD 서버 주소 (호스트명만, 프로토콜 제외) |
| `SLACK_WEBHOOK_URL` | Slack 알림 Webhook URL (선택) |
| `GITHUB_TOKEN` | GitHub Actions 자동 제공 (TFLint 플러그인 다운로드용) |

> **SCP 보안 정책**: 시크릿 값은 코드에 절대 하드코딩하지 않습니다.
> 모든 자격 증명은 GitHub Secrets 또는 환경변수로만 전달합니다.

---

## 워크플로우 실패 시 대응 방법

### `fmt-check` 실패

```bash
# 로컬에서 포맷 수정 후 재커밋
tofu fmt -recursive
# 또는
/usr/bin/make fmt
```

### `tflint` 실패

```bash
# TFLint 로컬 실행으로 오류 확인
tflint --chdir=environments/ --config=.tflint.hcl --format=compact
tflint --chdir=modules/<모듈명>/ --config=.tflint.hcl --format=compact
```

### `opentofu-validate` 실패

```bash
# 로컬 초기화 및 검증
cd environments
tofu init -backend=false
tofu validate
```

### `opa-test` 실패

```bash
# OPA 단위 테스트 로컬 실행
opa test policies/opa/ --verbose --format pretty
# 특정 파일만
opa test policies/opa/security.rego policies/opa/security_test.rego -v
```

### `kyverno-validate` 실패

```bash
# Kyverno CLI 로컬 실행
kyverno apply policies/kyverno/ --resource app-manifests/base/ --detailed-results
```

### `conftest-check` 실패

```bash
# tofu plan 후 conftest 로컬 실행
cd environments
tofu plan -var-file=dev.tfvars -out=dev.tfplan
tofu show -json dev.tfplan > /tmp/tfplan.json
conftest test /tmp/tfplan.json --policy policies/conftest/ --namespace terraform
```

### `argocd-sync` 실패

```bash
# Argo CD 동기화 상태 확인
argocd app list --selector environment=<환경>
# 수동 동기화
argocd app sync --selector environment=<환경> --prune
# 로그 확인
argocd app logs <앱명>
```

### 드리프트 감지 이슈 발생 시

1. Argo CD 대시보드에서 OutOfSync 앱 확인
2. 드리프트가 의도치 않은 경우: `argocd app sync --selector environment=<환경> --prune`
3. 드리프트가 의도적인 경우: 실제 상태를 Terraform 코드에 반영 후 PR 생성

---

## 로컬 검증 빠른 참조

```bash
# 전체 검증 (make 사용)
/usr/bin/make validate
/usr/bin/make security-scan
/usr/bin/make policy-test

# 개별 실행
tofu fmt -recursive -check   # 포맷 검사
tofu validate                # 유효성 검사
opa test policies/opa/ -v    # OPA 테스트
```
