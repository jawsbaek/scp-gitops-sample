<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 -->

# .github/ — GitHub Actions 및 CI/CD 설정

## Purpose

GitHub Actions를 통한 자동화 워크플로우와 커스텀 액션을 정의합니다.
PR 검증, 정책 검사, GitOps 동기화를 자동으로 수행합니다.

## Directory Structure

```
.github/
├── workflows/                         # GitHub Actions 워크플로우
│   ├── terraform-validate.yaml        # OpenTofu fmt, validate, security scan
│   ├── policy-check.yaml              # OPA, Kyverno, Conftest 정책 검증
│   ├── gitops-sync.yaml               # Argo CD 동기화 (자동/수동)
│   └── AGENTS.md
│
├── actions/                           # 커스텀 GitHub Actions
│   ├── setup-tofu/
│   │   └── action.yaml                # OpenTofu 설치 + SCP 자격증명
│   └── notify-slack/
│       └── action.yaml                # Slack 알림
│
└── AGENTS.md                          # 이 파일
```

## Key Files

| 파일 | 트리거 | 주요 검사 |
|------|--------|----------|
| `terraform-validate.yaml` | PR (environments/, modules/ 변경) | tofu fmt, tofu validate, TFLint, Checkov, tfsec |
| `policy-check.yaml` | PR (정책·인프라·GitOps 변경) | OPA, Kyverno, Conftest |
| `gitops-sync.yaml` | main branch push 또는 태그 | Argo CD 동기화 |

## Workflow Specifications

### terraform-validate.yaml

**트리거:**

- PR 이벤트 (main 브랜치 대상)
- paths: `environments/**`, `modules/**`

**작업 단계:**

1. **detect-changes** — 변경 파일 경로 필터링
2. **fmt-check** — `tofu fmt -recursive -check` (포맷 검사)
3. **opentofu-validate** — `tofu validate` (문법 검증)
4. **tflint** — TFLint 코드 품질 검사
5. **security-scan** — Checkov + tfsec 보안 스캔

**환경 변수:**

```yaml
TFLINT_VERSION: "v0.55.0"
TOFU_VERSION: "1.11.5"
```

> ⚠️ **주의**: TOFU_VERSION은 1.11.5이지만, 실제 OpenTofu 최신 안정은 1.8.8입니다.
> 이는 Terraform 버전과의 호환성 테스트 목적입니다.

### policy-check.yaml

**트리거:**

- PR 이벤트 (main 브랜치 대상)
- paths: `environments/**`, `modules/**`, `policies/**`, `app-manifests/**`, `cluster-services/**`, `gitops-control-plane/**`

**작업 단계:**

1. **detect-changes** — 정책, IaC, GitOps 변경 감지
2. **opa-test** — `opa test policies/opa/ -v` (K8s 런타임 정책)
3. **conftest-terraform** — `conftest test` (IaC 정책)
4. **kyverno-validate** — `kyverno apply` (ClusterPolicy 검증)

**환경 변수:**

```yaml
OPA_VERSION: "0.66.0"
CONFTEST_VERSION: "0.58.0"
KYVERNO_VERSION: "v1.17.1"
TOFU_VERSION: "1.11.5"
```

### gitops-sync.yaml

**트리거:**

- main branch push (모든 파일)
- 버전 태그: `v*.*.*` (prod), `v*.*.*-rc.*` (staging)

**작업:**

- **dev**: Argo CD 자동 동기화
- **staging**: 태그 `v*.*.*-rc.*` 자동 동기화
- **prod**: 태그 `v*.*.*` 수동 승인 후 동기화

## For AI Agents

### Working In This Directory

**워크플로우 실행 흐름 (로컬 테스트):**

```bash
# 1. 로컬에서 검증
/usr/bin/make validate ENV=dev      # terraform-validate 시뮬레이션
/usr/bin/make policy-test            # policy-check 시뮬레이션

# 2. PR 생성하면 GitHub Actions 자동 실행
git push origin feature/your-feature

# 3. GitHub UI에서 워크플로우 상태 확인
# 또는 CLI:
gh run list --repo jawsbaek/scp-gitops-gemini
gh run view <run-id>
```

**워크플로우 수정:**

```bash
# YAML 유효성 검사
yamllint .github/workflows/*.yaml

# 또는 VSCode: GitHub Actions 확장 사용
```

### Testing Requirements

**워크플로우 검증:**

- [ ] 모든 workflow YAML이 유효한지 확인
- [ ] 트리거 경로(paths)가 정확한지 확인
- [ ] 환경 변수(env) 버전이 최신인지 확인
- [ ] GitHub Secrets 필수 변수 설정 확인
- [ ] PR에서 모든 워크플로우 단계 성공

**필수 GitHub Secrets:**

```
SCP_ACCESS_KEY_DEV        # dev 환경 SCP API 키
SCP_SECRET_KEY_DEV        # dev 환경 SCP 비밀키
SCP_ACCESS_KEY_STAGING    # staging 환경
SCP_SECRET_KEY_STAGING
SCP_ACCESS_KEY_PROD       # prod 환경
SCP_SECRET_KEY_PROD
SCP_PROJECT_ID            # SCP 프로젝트 ID
SLACK_WEBHOOK_URL         # Slack 알림 (선택)
```

### Common Patterns

**1. 조건부 작업 (needs 및 if)**

```yaml
jobs:
  security-scan:
    name: 보안 스캔
    runs-on: ubuntu-latest
    needs: [opentofu-validate, detect-changes]
    if: needs.detect-changes.outputs.infra_changed == 'true'
    steps:
      - run: echo "Running security scan..."
```

**2. 아티팩트 업로드 및 공유**

```yaml
- name: 테스트 결과 저장
  uses: actions/upload-artifact@v4
  if: always()
  with:
    name: test-results
    path: reports/

- name: 아티팩트 다운로드 (다른 job)
  uses: actions/download-artifact@v4
  with:
    name: test-results
```

**3. PR 코멘트 추가**

```yaml
- name: 검증 결과 PR 코멘트
  uses: actions/github-script@v8
  with:
    script: |
      const message = `## ✅ 검증 완료\n\n모든 정책 검사를 통과했습니다.`;
      github.rest.issues.createComment({
        issue_number: context.issue.number,
        owner: context.repo.owner,
        repo: context.repo.repo,
        body: message
      });
```

**4. 실패 시 알림**

```yaml
- name: Slack 알림 (실패)
  if: failure()
  uses: ./.github/actions/notify-slack
  with:
    status: failure
    webhook_url: ${{ secrets.SLACK_WEBHOOK_URL }}
```

## Dependencies

| 도구 | 버전 | 역할 |
|------|------|------|
| OpenTofu | 1.8.8 (실제), 1.11.5 (테스트) | IaC 검증 |
| TFLint | v0.55.0 | 코드 품질 |
| Checkov | latest | 보안 스캔 |
| tfsec | v1.28+ | 보안 취약점 |
| OPA | 0.66.0 | K8s 런타임 정책 |
| Conftest | 0.58.0 | Terraform 정책 |
| Kyverno | v1.17.1 | K8s ClusterPolicy |

## 워크플로우 추가 시 체크리스트

- [ ] YAML 문법 검증: `yamllint`
- [ ] 트리거 설정: `on:` 섹션 명확히
- [ ] 환경 변수: 버전 고정 (latest 금지)
- [ ] 병렬 실행: `concurrency` 설정으로 중복 방지
- [ ] 타임아웃: 각 job에 `timeout-minutes` 설정
- [ ] 에러 처리: `continue-on-error` 또는 `if:` 조건
- [ ] 아티팩트: 중요 결과 저장 (`upload-artifact`)
- [ ] 알림: 실패 시 Slack/이메일 알림
- [ ] 문서: workflow 주석에 목적 및 단계 설명

## 참고 자료

- `./.github/workflows/AGENTS.md` — 각 워크플로우 상세 가이드
- `./.github/actions/AGENTS.md` — 커스텀 액션 문서
- `../AGENTS.md` — 루트 컨텍스트
- GitHub Actions 공식 문서: https://docs.github.com/en/actions
