# 브랜칭 전략 (Branching Strategy)

SCP GitOps 인프라 프로젝트의 브랜치 관리 규칙 및 배포 플로우를 정의합니다.

---

## 1. 개요

### 브랜치 역할 표

| 브랜치 | 역할 | 분기 기준 |
|--------|------|-----------|
| `main` | 유일한 통합 브랜치. 항상 배포 가능한 상태 유지 | — |
| `feature/*` | 개별 기능/설정 개발. `main`에서 분기 | `main` |
| `fix/*` | 비긴급 버그 수정. `main`에서 분기 | `main` |
| `docs/*` | 문서 단독 수정. `main`에서 분기 | `main` |
| `refactor/*` | 리팩토링 (기능 변경 없음). `main`에서 분기 | `main` |
| `hotfix/*` | 긴급 패치. `main`에서 분기 | `main` |

**핵심 원칙:**
- `main` 브랜치 **하나만** 유지 (`develop`, `staging` 브랜치 없음)
- 환경 분리는 브랜치가 아닌 `environments/` 디렉토리 구조 + 태그로 관리
- `main` 직접 커밋 금지. PR 머지로만 변경
- 모든 코드 변경은 PR 리뷰(최소 1명 승인) 필수
- **GitOps 소스**: 이 저장소(GitHub 템플릿) → GitLab(환경별) → Argo CD

---

## 2. 전체 플로우 다이어그램

### 일반 개발 플로우

```mermaid
flowchart TD
    FB["feature/PLAT-123-기능명"] -->|"PR 머지 (main ← feature/*)"| MAIN["main 브랜치"]
    MAIN -->|"GitLab CI 자동 반영"| GL_DEV["GitLab DEV Repo"]
    MAIN -->|"태그 v*.*.*-rc.* 또는 수동"| GL_STG["GitLab STAGING Repo"]
    MAIN -->|"태그 v*.*.* + 수동 승인"| GL_PRD["GitLab PROD Repo"]
    GL_DEV -->|"Argo CD Auto-Sync"| DEVENV(["dev 환경"])
    GL_STG -->|"Argo CD Auto-Sync"| STGENV(["staging 환경"])
    GL_PRD -->|"Argo CD 수동 승인"| PRDENV(["prod 환경"])
```

### 핫픽스 플로우

```mermaid
flowchart TD
    MAIN["main 브랜치"] -->|"분기"| HF["hotfix/PLAT-456-설명"]
    HF -->|"PR 머지 (main ← hotfix/*)"| MAIN
    MAIN -->|"태그 v*.*.* + 수동 승인"| PRDENV(["prod 환경 긴급 배포"])
```

---

## 3. 브랜치 유형별 명명 규칙

모든 브랜치명은 소문자와 하이픈(`-`)을 사용하며, Jira 이슈 번호를 포함합니다.

### 브랜치 접두사별 용도

| 접두사 | 용도 | CI 트리거 | 예시 |
|--------|------|:---------:|------|
| `feature/` | 신규 기능·인프라 모듈 추가 | validate, plan, scan | `feature/PLAT-123-ske-cluster-autoscaler` |
| `fix/` | 비긴급 버그 수정·설정 오류 | validate, plan, scan | `fix/PLAT-234-sg-rule-correction` |
| `docs/` | 문서 단독 수정 | 없음 (CI 스킵) | `docs/PLAT-345-security-guide-update` |
| `refactor/` | 리팩토링 (기능 변경 없음) | validate, plan | `refactor/PLAT-456-tf-module-restructure` |
| `hotfix/` | prod 긴급 장애·보안 취약점 | validate, plan, scan | `hotfix/PLAT-567-prod-iam-policy-fix` |

### 브랜치 명명 패턴

| 유형 | 패턴 | 예시 |
|------|------|------|
| 기능 개발 | `feature/PLAT-{번호}-{짧은-설명}` | `feature/PLAT-123-ske-cluster-autoscaler` |
| 버그 수정 | `fix/PLAT-{번호}-{짧은-설명}` | `fix/PLAT-234-sg-rule-correction` |
| 긴급 패치 | `hotfix/PLAT-{번호}-{짧은-설명}` | `hotfix/PLAT-456-prod-iam-policy-fix` |
| 문서 수정 | `docs/PLAT-{번호}-{짧은-설명}` | `docs/PLAT-567-branching-guide` |
| 리팩토링 | `refactor/PLAT-{번호}-{짧은-설명}` | `refactor/PLAT-789-tf-module-restructure` |
| 설정 변경 | `feature/PLAT-{번호}-config-{설명}` | `feature/PLAT-101-config-argocd-rbac` |
| 인프라 모듈 | `feature/PLAT-{번호}-tf-{설명}` | `feature/PLAT-102-tf-vpc-module-refactor` |

**규칙:**
- 설명 부분은 영문 소문자와 하이픈만 사용 (`_` 금지)
- 최대 길이: 63자 (Git 브랜치명 권장 한도)
- 이슈 번호 없이 작업할 경우 팀 리드와 협의 후 브랜치 생성

---

## 4. 일반 개발 플로우

### 단계별 명령어

**1단계: 기능 브랜치 생성**

```bash
# main 브랜치 최신화
git checkout main
git pull origin main

# 기능 브랜치 생성 및 이동
git checkout -b feature/PLAT-123-ske-cluster-autoscaler
```

**2단계: 개발 및 커밋**

```bash
# 변경 작업 수행 후 커밋
git add environments/dev/main.tf modules/ske-cluster/
git commit -m "feat(PLAT-123): SKE 클러스터 오토스케일러 설정 추가

- cluster_autoscaler_enabled 변수 추가
- dev/staging/prod 환경별 min/max 노드 수 설정
- 관련 IAM 정책 업데이트"

git push origin feature/PLAT-123-ske-cluster-autoscaler
```

**3단계: main으로 PR 생성 및 머지**

```bash
# GitHub CLI를 이용한 PR 생성
gh pr create \
  --base main \
  --title "feat(PLAT-123): SKE 클러스터 오토스케일러 설정 추가" \
  --body "## 변경 사항\n- ...\n\n## 테스트 결과\n- [ ] terraform validate 통과\n- [ ] terraform plan 검토 완료"
```

PR 머지 후 → **GitLab DEV Repo에 반영 → Argo CD 자동 동기화**로 dev 환경에 적용됩니다.

**4단계: staging / prod 환경 배포 (태그 기반)**

```bash
# staging 배포 (RC 태그)
git tag -a v1.3.0-rc.1 -m "release candidate: SKE 오토스케일러 (PLAT-123)"
git push origin v1.3.0-rc.1

# prod 배포 (정식 태그 + 수동 승인)
git tag -a v1.3.0 -m "release v1.3.0: SKE 오토스케일러 + IAM 정책 개선"
git push origin v1.3.0
```

태그 푸시 후 → **GitLab CI 파이프라인이 해당 환경에 배포를 트리거**합니다 (섹션 6 참조).

---

## 5. Hotfix 플로우

프로덕션 환경의 긴급 장애 또는 보안 취약점 대응 시 사용합니다.

### 단계별 명령어

**1단계: main에서 hotfix 브랜치 생성**

```bash
# main 브랜치 최신화
git checkout main
git pull origin main

# hotfix 브랜치 생성
git checkout -b hotfix/PLAT-456-prod-iam-policy-fix
```

**2단계: 패치 작업 및 커밋**

```bash
# 긴급 수정 작업 수행
git add environments/prod/
git commit -m "fix(PLAT-456): prod IAM 정책 과도한 권한 제거

- s3:* 권한을 필요한 최소 권한으로 제한
- 보안 감사(SEC-2026-001) 지적 사항 반영"

git push origin hotfix/PLAT-456-prod-iam-policy-fix
```

**3단계: main으로 PR 머지 (긴급 리뷰)**

```bash
# main으로 PR 생성 (핫픽스 레이블 + 긴급 리뷰 요청)
gh pr create \
  --base main \
  --title "fix(PLAT-456): [HOTFIX] prod IAM 정책 긴급 수정" \
  --label "hotfix,urgent" \
  --reviewer "@security-team,@sre-lead"
```

> **긴급 리뷰 절차:** 핫픽스 PR은 일반 2명 승인 요건을 유지하되, 팀 리드 1명 + 보안 담당자 1명이 30분 내 리뷰합니다. Slack `#hotfix-alert` 채널에 즉시 알림을 보냅니다.

**4단계: 패치 태그 생성 및 prod 긴급 배포**

```bash
# 머지 후 패치 태그 생성
git checkout main
git pull origin main
git tag -a v1.2.1 -m "hotfix: prod IAM 정책 긴급 수정 (PLAT-456)"
git push origin v1.2.1
```

태그 푸시 후 → **GitLab CI 파이프라인이 prod 배포를 트리거**합니다.

> **참고:** 단일 `main` 브랜치 전략이므로 backport(역머지)가 필요하지 않습니다. hotfix 내용은 이미 `main`에 반영되어 있습니다.

### 핫픽스 긴급 배포 체크리스트

```
[ ] 장애/취약점 내용을 Slack #incident 채널에 공유
[ ] hotfix 브랜치 생성 및 수정 완료
[ ] terraform validate 통과 확인
[ ] terraform plan (prod) 검토 — 예상치 못한 변경 없음 확인
[ ] PR 생성 후 팀 리드 + 보안 담당자에게 긴급 리뷰 요청
[ ] 최소 2명 승인 완료
[ ] main 머지 후 패치 태그(v*.*.{n+1}) 생성
[ ] GitLab CI prod 파이프라인 실행 확인
[ ] Argo CD prod 수동 승인 및 동기화 실행
[ ] 배포 후 5분 내 서비스 정상 확인
[ ] 인시던트 종료 선언 및 사후 분석 일정 수립
```

---

## 5-1. 릴리스 체리픽 절차

단일 `main` 브랜치 전략에서는 일반적으로 체리픽이 필요하지 않습니다. 그러나 아래 상황에서는 예외적으로 사용합니다.

### 체리픽이 필요한 경우

- `main`에 여러 기능이 머지되었으나, 특정 커밋만 긴급하게 배포해야 할 때
- 이미 main에 병합된 hotfix를 별도 릴리스 태그에 반영해야 할 때

### 체리픽 절차

```bash
# 1. 체리픽할 커밋 해시 확인
git log --oneline main | head -20

# 2. 체리픽 대상 확인 (변경 내용 사전 검토)
git show <commit-hash>

# 3. 임시 릴리스 브랜치 생성 (직접 main에 체리픽하지 않음)
git checkout -b feature/PLAT-999-cherry-pick-hotfix-for-v1-3-1 main

# 4. 체리픽 적용
git cherry-pick <commit-hash>
# 충돌 발생 시:
# git cherry-pick --continue  (충돌 해결 후)
# git cherry-pick --abort     (취소)

# 5. PR 생성 후 일반 리뷰 절차 진행
gh pr create \
  --base main \
  --title "chore(PLAT-999): [cherry-pick] hotfix v1.2.1 → v1.3.1 반영" \
  --body "## 체리픽 대상\n- 커밋: <commit-hash>\n- 내용: ..."

# 6. 머지 후 새 태그 생성
git checkout main && git pull origin main
git tag -a v1.3.1 -m "patch: v1.2.1 hotfix 반영 (cherry-pick)"
git push origin v1.3.1
```

> **주의:** 체리픽은 커밋 히스토리를 복잡하게 만들 수 있습니다. 가능하면 일반 PR 흐름을 따르고, 불가피한 경우에만 사용하세요.

---

## 6. 태그 기반 Prod 배포 절차

### 자동 배포 트리거 조건 상세

태그 패턴에 따라 트리거되는 환경과 파이프라인이 다릅니다.

| 태그 패턴 | 대상 환경 | 트리거 파이프라인 | 승인 방식 | 예시 |
|-----------|-----------|-----------------|:---------:|------|
| `v*.*.*-rc.*` | staging | GitLab STAGING CI → tofu plan → Argo CD sync | **자동** | `v1.3.0-rc.1` |
| `v*.*.*-rc.*` | dev | GitLab DEV CI (이미 자동 동기화 중) | 자동 | — |
| `v*.*.*` | prod | GitLab PROD CI → tofu plan → **수동 승인** → Argo CD sync | **수동** | `v1.3.0` |
| `v*.*.*` (hotfix) | prod | 동일 (PATCH 버전 증가) | **수동** | `v1.2.1` |

> **RC 태그 규칙:** `v{MAJOR}.{MINOR}.{PATCH}-rc.{N}` 형식. N은 1부터 순차 증가.
> RC 태그는 staging 검증 후 최종 릴리스 태그(`v*.*.*`)로 승격됩니다.

### 방법 A: 수동 Argo CD 동기화

```bash
# Argo CD CLI를 이용한 수동 동기화
argocd app sync scp-prod-cluster-services
argocd app sync scp-prod-app-manifests

# 동기화 상태 확인
argocd app get scp-prod-cluster-services
argocd app get scp-prod-app-manifests

# 또는 Makefile 명령어 사용
/usr/bin/make argocd-sync ENV=prod
```

### 방법 B: 태그 기반 자동 배포 (권장)

태그 명명 규칙: `v{MAJOR}.{MINOR}.{PATCH}`

```bash
# main 브랜치에서 태그 생성 및 푸시
git checkout main
git pull origin main

# 시맨틱 버저닝에 따라 태그 생성
git tag -a v1.3.0 -m "release v1.3.0: SKE 오토스케일러 + IAM 정책 개선"

# 태그 푸시 → GitHub Actions 자동 트리거
git push origin v1.3.0
```

**버저닝 기준:**

| 변경 유형 | 버전 증가 | 예시 |
|-----------|-----------|------|
| 인프라 주요 변경 (VPC, 클러스터 신규) | MAJOR | `v2.0.0` |
| 기능 추가 (모듈 추가, 서비스 배포) | MINOR | `v1.3.0` |
| 버그 수정, 설정 변경, hotfix | PATCH | `v1.2.1` |

**태그 푸시 후 자동 실행 파이프라인:**

```mermaid
flowchart TD
    TAG["git push origin v*.*.*"] --> GA["GitHub Actions\nrelease.yml"]
    GA --> PLAN["terraform plan (prod)"]
    PLAN --> COMMENT["플랜 결과 PR 코멘트 등록"]
    COMMENT --> APPROVAL["수동 승인 대기\nenvironment: prod"]
    APPROVAL --> SYNC["argocd app sync (prod)"]
    SYNC --> DONE(["prod 배포 완료"])
```

---

## 7. GitHub / GitLab 브랜치 보호 규칙 설정 가이드

### GitHub 브랜치 보호 규칙 (이 저장소)

GitHub 저장소 설정 (`Settings > Branches > Branch protection rules`)에서 아래 규칙을 적용합니다.
단일 `main` 브랜치 전략이므로 보호 규칙은 `main`에만 설정합니다.

#### main 브랜치

| 설정 항목 | 값 | 설명 |
|-----------|-----|------|
| Require a pull request before merging | 활성화 | 직접 푸시 금지 |
| Required approvals | `2` | 최소 2명 승인 필요 |
| Dismiss stale pull request approvals | 활성화 | 새 커밋 시 기존 승인 무효화 |
| Require review from Code Owners | 활성화 | CODEOWNERS 파일 기반 리뷰어 지정 |
| Require status checks to pass | 활성화 | CI 통과 필수 |
| Required status checks | `terraform-validate`, `security-scan`, `policy-test` | 통과해야 하는 CI 항목 |
| Require branches to be up to date | 활성화 | 머지 전 최신화 필수 |
| Require signed commits | 활성화 | GPG 서명 커밋 필수 |
| Include administrators | 활성화 | 관리자도 규칙 적용 |
| Allow force pushes | 비활성화 | 강제 푸시 금지 |
| Allow deletions | 비활성화 | 브랜치 삭제 금지 |

#### GitHub CLI로 보호 규칙 설정

```bash
# GitHub CLI로 main 브랜치 보호 규칙 설정
gh api repos/{owner}/{repo}/branches/main/protection \
  --method PUT \
  --field required_status_checks='{"strict":true,"contexts":["terraform-validate","security-scan","policy-test"]}' \
  --field enforce_admins=true \
  --field required_pull_request_reviews='{"required_approving_review_count":2,"dismiss_stale_reviews":true,"require_code_owner_reviews":true}' \
  --field restrictions=null \
  --field allow_force_pushes=false \
  --field allow_deletions=false
```

### GitLab 브랜치 보호 규칙 (환경별 GitLab 저장소)

각 환경(dev/staging/prod)의 GitLab 저장소에 아래 설정을 적용합니다.

#### dev / staging GitLab 저장소 설정

GitLab `Settings > Repository > Protected branches`에서 설정합니다.

| 항목 | 설정값 |
|------|--------|
| 보호 브랜치 | `main` |
| Allowed to merge | `Maintainers` |
| Allowed to push | `No one` (CI/CD만 허용) |
| Allowed to force push | 비활성화 |
| Code owner approval | 비활성화 (dev/staging은 생략 가능) |

GitLab CI/CD 변수 설정 (`Settings > CI/CD > Variables`):

```
SCP_ACCESS_KEY        (환경별, protected, masked)
SCP_SECRET_KEY        (환경별, protected, masked)
SCP_PROJECT_ID        (공통, protected)
ARGOCD_SERVER         (환경별)
ARGOCD_AUTH_TOKEN     (환경별, protected, masked)
```

#### prod GitLab 저장소 설정

| 항목 | 설정값 |
|------|--------|
| 보호 브랜치 | `main` |
| Allowed to merge | `Maintainers` |
| Allowed to push | `No one` |
| Allowed to force push | 비활성화 |
| Code owner approval | **활성화** |
| Protected tags | `v*.*.*` (Maintainers만 생성 가능) |

추가 설정:

```
# prod는 환경 보호(Environment protection) 활성화
# Settings > CI/CD > Environments > prod
# - Required approvals: 1 (SRE팀 리드)
# - Allowed to deploy: SRE 그룹
```

---

## 8. Merge Request 템플릿

PR/MR 생성 시 아래 체크리스트를 활용하여 리뷰어가 맥락을 빠르게 파악할 수 있게 합니다.

### GitHub PR 템플릿

실제 템플릿 파일: [`.github/pull_request_template.md`](../.github/pull_request_template.md)

PR 생성 시 GitHub가 자동으로 본문에 삽입합니다. 주요 항목은 다음과 같습니다.

**포함 섹션:**

| 섹션 | 내용 |
|------|------|
| 개요 | 변경 내용 요약 |
| 변경 유형 | feat / fix / hotfix / refactor / docs / chore |
| 관련 이슈 | Jira/GitHub 이슈 번호 연결 (`Closes #번호`) |
| 수정된 환경 | dev / staging / prod / modules / policies 체크 |
| SCP 보안 체크리스트 | Provider v2, 리전, 레지스트리, SecurityContext 등 |
| IaC 검증 결과 | `tofu validate`, `tofu plan`, `security-scan`, `policy-test` |
| 변경 영향도 | 재생성 여부, 다운타임, 롤백 가능 여부 |
| terraform plan 요약 | `Plan: X to add, Y to change, Z to destroy` 붙여넣기 |

### 핫픽스 전용 간소화 체크리스트

핫픽스 PR 생성 시 본문에 아래 항목을 포함합니다.

**필수 기재 항목:**

- **장애/취약점 내용:** 무엇이 문제인지 한 줄로 설명
- **수정 내용:** 어떻게 수정했는지
- **영향 범위:** 어떤 리소스/서비스에 영향을 주는지

**검증 체크리스트:**

- `tofu validate` 통과
- `tofu plan (prod)` 검토 — 의도한 변경만 포함
- 롤백 방법 확인

**긴급 연락:**

- Slack `#incident` 채널 공유 완료
- 담당자: `@{SRE리드}` `@{보안담당자}` 태그

---

## 9. GitHub Actions CI 트리거 정리

변경된 파일 경로에 따라 실행되는 CI 항목이 결정됩니다.

### 브랜치별 트리거 조건 (main 대상 PR)

| 변경 경로 | terraform validate | terraform plan | security-scan | policy-test |
|-----------|:-----------------:|:--------------:|:-------------:|:-----------:|
| `environments/{env}/**` | 활성화 | 활성화 (해당 환경) | 활성화 | — |
| `modules/**` | 활성화 | 활성화 (전체 환경) | 활성화 | — |
| `app-manifests/overlays/{env}/**` | — | — | — | 활성화 |
| `cluster-services/**` | — | — | — | 활성화 |
| `gitops-control-plane/**` | — | — | — | 활성화 |
| `policies/**` | — | — | — | 활성화 |
| `docs/**` | — | — | — | — |

> **참고:** GitOps 동기화(`argocd sync`)는 PR 머지 후 **각 환경 GitLab CI 파이프라인**이 담당합니다. GitHub Actions는 검증(validate, plan, scan)만 수행합니다.

### 태그 트리거 상세

| 태그 패턴 | 대상 환경 | 실행 항목 | 승인 방식 |
|-----------|-----------|-----------|:---------:|
| `v*.*.*-rc.*` | staging | GitLab CI → tofu plan → Argo CD Auto-Sync | 자동 |
| `v*.*.*` | prod | GitLab CI → tofu plan → 수동 승인 → Argo CD 동기화 | **수동** |

### GitHub Actions 경로 필터 설정 예시

```yaml
# .github/workflows/terraform.yml 경로 필터 예시
on:
  pull_request:
    branches: [main]
    paths:
      - 'environments/**'
      - 'modules/**'

# .github/workflows/policy-check.yml 경로 필터 예시
on:
  pull_request:
    branches: [main]
    paths:
      - 'app-manifests/overlays/**'
      - 'cluster-services/**'
      - 'gitops-control-plane/**'
      - 'policies/**'
  # 문서 변경은 트리거에서 제외
  # docs/**, CLAUDE.md, README.md 는 paths에 포함하지 않음
```

---

## 10. Argo CD 동기화 정책 요약

각 환경은 독립된 Argo CD 인스턴스를 가지며, 각자의 **GitLab 저장소**를 소스로 사용합니다.

| 환경 | GitOps 소스 | 자동 동기화 | 자동 정리(Prune) | 자동 복구(SelfHeal) | 수동 동기화 |
|------|------------|:-----------:|:----------------:|:------------------:|:-----------:|
| `dev` | GitLab DEV Repo (`main`) | 활성화 | 활성화 | 활성화 | 가능 |
| `staging` | GitLab STAGING Repo (`main`) | 활성화 | 활성화 | 활성화 | 가능 |
| `prod` | GitLab PROD Repo (`main`, 태그) | 비활성화 | 비활성화 | 비활성화 | 필수 |

### dev / staging 환경 동기화 정책 (ApplicationSet 예시)

```yaml
# gitops-control-plane/apps/applicationset.yaml
syncPolicy:
  automated:
    prune: true       # 제거된 리소스 자동 삭제
    selfHeal: true    # 드리프트 발생 시 자동 복구
  syncOptions:
    - CreateNamespace=true
    - PrunePropagationPolicy=foreground
    - PruneLast=true
```

### prod 환경 동기화 정책

```yaml
# gitops-control-plane/apps/applicationset.yaml (prod 환경)
syncPolicy:
  # automated 블록 없음 → 수동 동기화만 허용
  syncOptions:
    - CreateNamespace=false   # prod는 네임스페이스 자동 생성 금지
    - PrunePropagationPolicy=foreground
    - PruneLast=true
```

### prod 환경 수동 동기화 명령어

```bash
# 변경 미리보기 (dry-run)
argocd app diff scp-prod-cluster-services
argocd app diff scp-prod-app-manifests

# 실제 동기화 실행
argocd app sync scp-prod-cluster-services --prune
argocd app sync scp-prod-app-manifests --prune

# 동기화 상태 및 헬스 체크
argocd app wait scp-prod-app-manifests --health --timeout 300

# Makefile 명령어 활용
/usr/bin/make argocd-sync ENV=prod
```

---

## 참고 문서

- [ARCHITECTURE.md](./ARCHITECTURE.md) — 전체 인프라 아키텍처
- [CONTRIBUTING.md](./CONTRIBUTING.md) — 기여 가이드라인
- [SECURITY.md](./SECURITY.md) — 보안 정책
- [Argo CD 공식 문서](https://argo-cd.readthedocs.io/) — Argo CD 동기화 정책 상세

---

## 관련 문서

| 문서 | 내용 |
|------|------|
| [CONTRIBUTING.md](./CONTRIBUTING.md) | PR 작성 규칙·코딩 컨벤션·기여 가이드 |
| [ARCHITECTURE.md](./ARCHITECTURE.md) | GitOps 엔진(Argo CD) 동기화 전략 상세 |
| [operator-guide.md](./operator-guide.md) | prod 수동 동기화·배포 운영 절차 |

---

[상위 문서로 돌아가기 → README.md](../README.md)

> 마지막 업데이트: 2026-03-09
