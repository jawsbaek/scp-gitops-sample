<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 -->

# .github/workflows/ — GitHub Actions 워크플로우 상세 가이드

## Purpose

SCP GitOps 프로젝트의 CI/CD 파이프라인을 자동화하는 GitHub Actions 워크플로우입니다.
각 워크플로우는 특정 변경 경로에 대해 검증을 수행하며, PR 코멘트로 결과를 피드백합니다.

## Workflows Overview

| 워크플로우 | 파일 | 트리거 | 대상 | 소요 시간 |
|-----------|------|--------|------|----------|
| Terraform 검증 | `terraform-validate.yaml` | PR (IaC 변경) | environments/, modules/ | 5-10분 |
| 정책 검증 | `policy-check.yaml` | PR (정책/IaC/GitOps 변경) | 정책, 인프라, K8s 매니페스트 | 3-5분 |
| GitOps 동기화 | `gitops-sync.yaml` | main push, 태그 | Argo CD | 1-2분 |

## terraform-validate.yaml

**목적**: OpenTofu 코드 품질, 호환성, 보안 검증

**트리거:**

```yaml
on:
  pull_request:
    branches:
      - main
    paths:
      - 'environments/**'
      - 'modules/**'
```

**주요 작업:**

### 1. detect-changes (변경 감지)

```yaml
outputs:
  infra_changed: ${{ steps.compute.outputs.infra_changed }}
```

environments/ 또는 modules/ 변경 여부 판단.

### 2. fmt-check (포맷 검사)

```bash
tofu fmt -recursive -check -diff
```

- 모든 .tf 파일이 OpenTofu 표준 형식을 준수하는지 확인
- 실패 시 `tofu fmt -recursive` 명령 제시

### 3. opentofu-validate (문법 검증)

```bash
cd environments
tofu init -backend=false -input=false
tofu validate -no-color
```

- 각 환경의 Terraform 설정 유효성 검사
- SCP 자격증명 설정 후 실행 (backend=false로 S3 엔드포인트 스킵)

### 4. tflint (코드 품질)

```bash
tflint --chdir="environments/" --config=".tflint.hcl"
```

- 명명 규칙, 사용되지 않는 변수, 잠재적 버그 감지
- 모듈별로 개별 실행

### 5. security-scan (보안 검사)

**Checkov:**

```bash
checkov \
  --directory . \
  --framework terraform \
  --output-format sarif
```

- IaC 보안 정책 검사
- CKV_TF_1 (remote 백엔드 필수) 제외

**tfsec:**

```bash
tfsec . --format sarif
```

- 보안 취약점 탐지
- soft_fail=true로 경고만 수집

**PR 코멘트 예시:**

```
## 🔒 보안 스캔 결과

| 도구 | 결과 |
|------|------|
| Checkov | ✅ 통과 |
| tfsec | ⚠️ 경고 |

상세 결과는 GitHub Security 탭에서 확인하세요.
```

## policy-check.yaml

**목적**: OPA, Kyverno, Conftest 정책 검증

**트리거:**

```yaml
on:
  pull_request:
    branches:
      - main
    paths:
      - 'environments/**'
      - 'modules/**'
      - 'policies/**'
      - 'app-manifests/**'
      - 'cluster-services/**'
      - 'gitops-control-plane/**'
```

**주요 작업:**

### 1. detect-changes (경로별 감지)

```yaml
outputs:
  infra: ${{ steps.filter.outputs.infra }}
  policy: ${{ steps.filter.outputs.policy }}
  gitops: ${{ steps.filter.outputs.gitops }}
```

변경 경로를 구분하여 이후 작업을 조건부로 실행.

### 2. opa-test (K8s 런타임 정책)

```bash
opa test policies/opa/ -v
```

- security.rego, data-sovereignty.rego, cost-control.rego, networking.rego 검증
- 모든 *_test.rego 단위 테스트 실행

**실패 예시:**

```
FAIL: test_deny_unregistered_image
  Rule: deny[msg] (미승인 레지스트리)
  Expected: deny message
  Got: no denial
```

### 3. conftest-terraform (IaC 정책)

```bash
cd environments
tofu plan -json -var-file=dev.tfvars > plan.json
conftest test -p ../policies/conftest/terraform/ plan.json
```

- region.rego: 허용 리전 검증
- tags.rego: 필수 태그 검증
- security.rego: 암호화, lifecycle 검증

**실패 예시:**

```
FAIL - plan.json - [SCP-TF-REGION] aws_instance 'web': 리전 'us-east-1' 미허용
```

### 4. kyverno-validate (ClusterPolicy)

```bash
kyverno apply policies/kyverno/*.yaml \
  --resource app-manifests/**/kustomization.yaml
```

- disallow-latest-tag, require-labels, restrict-registries 등 검증
- 실제 배포 전 매니페스트 사전 검증

## gitops-sync.yaml

**목적**: Argo CD 자동 동기화

**트리거:**

```yaml
on:
  push:
    branches:
      - main
  create:
    tags:
      - 'v*.*.*'           # prod 배포
      - 'v*.*.*-rc.*'      # staging 배포
```

**동기화 전략:**

| 브랜치/태그 | 대상 | 방식 |
|-----------|------|------|
| main | dev | 자동 (argocd app sync) |
| v*.*.*-rc.* | staging | 자동 |
| v*.*.* | prod | 수동 승인 필요 |

**주요 작업:**

```bash
# dev 자동 동기화
argocd app sync dev-app --prune --force

# prod 수동 승인 (PR 코멘트 또는 CLI)
argocd app sync prod-app --prune
```

## For AI Agents

### Working In This Directory

**로컬에서 워크플로우 시뮬레이션:**

```bash
# terraform-validate 시뮬레이션
/usr/bin/make validate ENV=dev
tofu fmt -recursive -check
tflint --chdir=environments/

# policy-check 시뮬레이션
/usr/bin/make policy-test
opa test policies/opa/ -v
conftest test -p policies/conftest/terraform/ <(tofu plan -json)

# gitops-sync 수동 실행
argocd app sync dev-app --prune
```

**워크플로우 실행 상태 확인:**

```bash
# GitHub CLI 사용
gh run list --repo jawsbaek/scp-gitops-gemini

# 특정 워크플로우 실행 상세 보기
gh run view <run-id> --log

# 재실행 (PR에서)
gh run rerun <run-id>
```

### Testing Requirements

**워크플로우 추가 시 검증:**

- [ ] YAML 문법: `yamllint .github/workflows/your-workflow.yaml`
- [ ] 트리거 경로: `paths:` 정확성 확인
- [ ] 환경 변수: 버전 지정 (latest 금지)
- [ ] 병렬성: `concurrency` 설정으로 중복 실행 방지
- [ ] PR 테스트: feature 브랜치로 PR 생성하여 실행 확인
- [ ] 타임아웃: 각 job에 적절한 `timeout-minutes` 설정
- [ ] Secrets: 필수 GitHub Secrets 설정 확인

### Common Patterns

**1. 조건부 작업 실행**

```yaml
jobs:
  security-scan:
    needs: [opentofu-validate, detect-changes]
    if: needs.detect-changes.outputs.infra_changed == 'true'
    runs-on: ubuntu-latest
    # ...
```

**2. PR 코멘트 피드백**

```yaml
- name: 검증 결과 PR 코멘트
  uses: actions/github-script@v8
  with:
    script: |
      const message = `## ✅ Terraform 검증 완료\n\n모든 체크를 통과했습니다.`;
      github.rest.issues.createComment({
        issue_number: context.issue.number,
        owner: context.repo.owner,
        repo: context.repo.repo,
        body: message
      });
```

**3. 아티팩트 저장 및 다운로드**

```yaml
# 저장
- name: 스캔 결과 업로드
  uses: actions/upload-artifact@v4
  with:
    name: scan-results
    path: reports/

# 다운로드 (다른 job에서)
- name: 스캔 결과 다운로드
  uses: actions/download-artifact@v4
  with:
    name: scan-results
```

**4. 환경 변수 설정**

```yaml
env:
  TOFU_VERSION: "1.8.8"      # 최신 안정 버전
  OPA_VERSION: "0.66.0"      # 고정 버전 필수
  TF_INPUT: "false"          # 대화형 입력 비활성화
  TF_IN_AUTOMATION: "true"   # 자동화 모드
```

## 워크플로우 성능 최적화

**병렬 실행 활성화:**

```yaml
jobs:
  fmt-check:
    runs-on: ubuntu-latest
    # ...
  
  tflint:
    needs: fmt-check           # fmt-check 완료 후 실행
    runs-on: ubuntu-latest
    # ...
  
  security-scan:
    needs: opentofu-validate   # opentofu-validate와 병렬 가능
    runs-on: ubuntu-latest
    # ...
```

**캐싱 활성화:**

```yaml
- name: Terraform 플러그인 캐시
  uses: actions/cache@v4
  with:
    path: ~/.terraform/plugin-cache
    key: ${{ runner.os }}-terraform-cache
```

## 워크플로우 추가 시 체크리스트

- [ ] YAML 유효성 검사
- [ ] 트리거 설정 (on:, branches, paths)
- [ ] 환경 변수 버전 고정
- [ ] 병렬 실행 최적화 (needs 설정)
- [ ] 타임아웃 설정 (job당 5-10분)
- [ ] 아티팩트 저장 (실패 원인 분석용)
- [ ] PR 피드백 (github-script)
- [ ] 에러 처리 (continue-on-error, if: always())
- [ ] 주석 추가 (목적, 단계 설명)

## 참고 자료

- `../AGENTS.md` — GitHub Actions 설정 개요
- `../../AGENTS.md` — 루트 컨텍스트
- GitHub Actions 공식 문서: https://docs.github.com/en/actions
- OpenTofu 공식 문서: https://opentofu.org/
