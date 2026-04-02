# CI/CD 개발자 가이드

SCP GitOps 프로젝트의 PR 생성부터 프로덕션 배포까지 전체 흐름을 설명합니다.

---

## 전체 배포 흐름

```mermaid
flowchart TD
    DEV[로컬 개발] --> BRANCH[feature/* 브랜치 생성]
    BRANCH --> COMMIT[코드 커밋 + 로컬 검증\nmake validate]
    COMMIT --> PR[PR 생성\nfeature/* → main]

    PR --> CI_TF[terraform-validate\n포맷·린트·보안·유효성]
    PR --> CI_POL[policy-check\nOPA·Kyverno·Conftest]

    CI_TF & CI_POL --> REVIEW{코드 리뷰\n+ CI 통과?}
    REVIEW -->|거절| COMMIT
    REVIEW -->|승인| MERGE[main 머지]

    MERGE --> TAG_RC[RC 태그 생성\ngit tag v1.2.0-rc.1]
    TAG_RC --> STAGING[GitOps 동기화\nstaging 자동 배포]
    STAGING --> QA{스테이징 검증}

    QA -->|실패| COMMIT
    QA -->|통과| TAG_PROD[정식 태그 생성\ngit tag v1.2.0]
    TAG_PROD --> PROD_SYNC[GitOps 동기화\nprod 수동 승인 후 배포]

    style DEV fill:#95A5A6,color:#fff
    style MERGE fill:#2ECC71,color:#fff
    style STAGING fill:#3498DB,color:#fff
    style PROD_SYNC fill:#E74C3C,color:#fff
```

---

## 1단계: 로컬 개발 및 사전 검증

### 브랜치 전략

```bash
# feature 브랜치 생성 (kebab-case 권장)
git checkout -b feature/add-monitoring-alert

# 작업 완료 후 커밋
git add environments/dev.tfvars modules/security/main.tf
git commit -m "feat: 모니터링 알림 규칙 추가"
```

**브랜치 명명 규칙**:
- `feature/<기능명>` — 신규 기능
- `fix/<버그명>` — 버그 수정
- `docs/<문서명>` — 문서 변경
- `refactor/<대상>` — 리팩터링

### PR 전 로컬 검증 (필수)

```bash
# 1. OpenTofu 포맷 정리
tofu fmt -recursive

# 2. 전체 검증 (포맷 + validate + 보안 스캔)
/usr/bin/make validate

# 3. 정책 테스트
/usr/bin/make policy-test

# 4. 보안 스캔
/usr/bin/make security-scan
```

**`make help`로 전체 명령 확인**:
```bash
/usr/bin/make help
```

---

## 2단계: PR 생성 및 CI 파이프라인

### PR 생성 시 자동 실행되는 검사

PR을 `main` 브랜치로 생성하면 변경 경로에 따라 워크플로우가 자동 실행됩니다.

#### 경로별 트리거 매핑

| 변경 경로 | 실행 워크플로우 | 실행 잡 |
|-----------|----------------|---------|
| `environments/**`, `modules/**` | terraform-validate | fmt-check, tflint, opentofu-validate, security-scan |
| `environments/**`, `modules/**` | policy-check | opa-test, conftest-check |
| `policies/**` | policy-check | opa-test, kyverno-validate, conftest-check |
| `app-manifests/**`, `cluster-services/**`, `gitops-control-plane/**` | policy-check | kyverno-validate |

#### PR 코멘트로 결과 자동 게시

각 CI 잡은 결과를 PR 코멘트로 자동 게시합니다:

- **포맷 오류**: 수정 명령어 안내
- **OPA 테스트**: 상세 결과 + 커버리지 (접기/펼치기)
- **Kyverno 검증**: 정책 위반 상세 내용
- **Conftest 체크**: 위반 항목 표 형식 요약
- **보안 스캔**: Checkov/tfsec 결과 + GitHub Security 탭 링크
- **정책 검사 요약**: 전체 통과/실패 최종 요약

### CI 실패 시 대응

```bash
# 포맷 실패 → 자동 수정
tofu fmt -recursive && git add -u && git commit -m "style: tofu fmt 적용"

# OPA 테스트 실패 → 로컬 디버그
opa test policies/opa/ --verbose --format pretty

# Conftest 실패 → 플랜 재검사
cd environments
tofu plan -var-file=dev.tfvars -out=plan.tfplan
tofu show -json plan.tfplan | conftest test - --policy policies/conftest/ --namespace terraform

# TFLint 실패 → 상세 오류 확인
tflint --chdir=environments/ --config=.tflint.hcl --format=default
```

---

## 3단계: 코드 리뷰 및 머지

### 머지 전 체크리스트

- [ ] CI 전체 통과 (초록 체크)
- [ ] 최소 1명 이상 승인
- [ ] SCP 보안 정책 준수 확인:
  - [ ] 자격 증명 하드코딩 없음
  - [ ] 허용 리전 (`kr-west1`, `kr-east1`) 만 사용
  - [ ] 컨테이너 이미지: `registry.example.com` 또는 SCR 전용
  - [ ] Pod SecurityContext 설정 완료
  - [ ] `latest` 태그 미사용
- [ ] Terraform 변경 시 `tofu plan` 결과 리뷰에 첨부

### Squash Merge 권장

```bash
# GitHub UI에서 "Squash and merge" 선택
# 또는
git merge --squash feature/add-monitoring-alert
git commit -m "feat: 모니터링 알림 규칙 추가 (#42)"
```

---

## 4단계: 스테이징 배포 (RC 태그)

머지 후 스테이징 배포는 RC 태그로 트리거합니다.

```bash
# main 최신 상태로 업데이트
git checkout main && git pull

# RC 태그 생성 및 push
git tag -a v1.2.0-rc.1 -m "release candidate: 모니터링 알림 추가"
git push origin v1.2.0-rc.1
```

**자동 배포 흐름**:
1. `v*.*.*-rc.*` 태그 push 감지
2. `compute-matrix` 잡: `environments=["staging"]` 결정
3. `argocd-sync` 잡: staging Argo CD에 로그인 후 동기화
4. Argo CD가 `app-manifests/overlays/staging/**` 매니페스트 적용
5. 동기화 결과를 GitHub Actions Summary 및 Slack으로 알림

**Argo CD 동기화 동작**:
- `--prune`: 삭제된 리소스 정리
- `--timeout 300`: 동기화 최대 5분 대기
- `--health --timeout 600`: 헬스 체크 최대 10분 대기

### 스테이징 검증

```bash
# Argo CD에서 앱 상태 확인
argocd app list --selector environment=staging

# 특정 앱 로그 확인
argocd app logs <앱명> --follow

# 헬스 체크
ENV=staging /usr/bin/make health-check
```

---

## 5단계: 프로덕션 배포 (정식 태그)

스테이징 검증 완료 후 정식 태그로 프로덕션 배포합니다.

```bash
# 정식 릴리스 태그 생성 및 push
git tag -a v1.2.0 -m "release: 모니터링 알림 추가 (staging 검증 완료)"
git push origin v1.2.0
```

**prod 배포 특이사항**:

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| Argo CD 동기화 | 자동 | 태그 push 자동 | 태그 push 자동 + 수동 승인 권장 |
| Argo CD Auto-Sync | 활성 | 활성 | 비활성 (수동) |
| 롤백 방법 | 이전 태그 재배포 | 이전 태그 재배포 | `argocd app rollback` |

**prod 수동 동기화 (권장)**:
```bash
# 1. 배포 전 현재 상태 확인
argocd app list --selector environment=prod

# 2. Dry-run으로 변경 내용 미리 확인
argocd app diff <앱명>

# 3. 수동 동기화 실행
argocd app sync --selector environment=prod --prune

# 4. 헬스 대기
argocd app wait --selector environment=prod --health --timeout 600
```

---

## 긴급 배포 (Hotfix)

프로덕션 긴급 수정 시 `workflow_dispatch`를 사용합니다.

### GitHub Actions에서 수동 실행

1. Actions 탭 → `GitOps 동기화` 워크플로우 선택
2. "Run workflow" 클릭
3. 옵션 선택:
   - **environment**: `prod` (또는 `all`)
   - **force_sync**: `true` (드리프트 무시하고 Git 상태로 강제 복구 시)
4. "Run workflow" 실행

### CLI로 수동 실행

```bash
# GitHub CLI 사용
gh workflow run gitops-sync.yaml \
  -f environment=prod \
  -f force_sync=false
```

---

## 드리프트 감지 및 대응

### 자동 드리프트 감지 활성화

`gitops-sync.yaml` 파일의 schedule 주석을 해제하세요:

```yaml
# gitops-sync.yaml 상단 (현재 주석 처리됨)
on:
  schedule:
    - cron: '0 0 * * 1-5'  # 평일 UTC 00:00 (KST 09:00)
  workflow_dispatch:
    # ...
```

### 드리프트 발견 시 대응

**옵션 1**: Git 상태로 복구 (권장)
```bash
# Argo CD 동기화로 Git 상태 복구
argocd app sync --selector environment=<환경> --prune
```

**옵션 2**: 실제 상태를 Git에 반영
```bash
# 실제 인프라를 Terraform 코드에 반영
tofu plan -var-file=<환경>.tfvars   # 차이 확인
# Terraform 코드 수정 후 PR 생성
```

---

## 파이프라인 최적화 팁

### 캐시 활용

현재 워크플로우는 매 실행 시 도구를 다운로드합니다. 속도 개선을 위해 캐시를 추가할 수 있습니다:

```yaml
# OpenTofu 바이너리 캐시 예시
- uses: actions/cache@v4
  with:
    path: ~/.local/bin/tofu
    key: tofu-${{ env.TOFU_VERSION }}
```

### 병렬 실행 활용

`terraform-validate`와 `policy-check`는 독립적으로 병렬 실행됩니다. 추가로 각 워크플로우 내부 잡도 가능한 병렬화되어 있습니다:

- `fmt-check`와 `opentofu-validate`는 병렬 실행 가능 (현재는 fmt-check → validate 순서)
- `opa-test`, `kyverno-validate`, `conftest-check`는 병렬 실행 (이미 적용)

### 변경 경로 필터링

불필요한 CI 실행을 줄이는 핵심은 `dorny/paths-filter`입니다. 문서나 스크립트만 변경한 PR에서는 Terraform 검증이 실행되지 않습니다.

```
docs/**  →  어떤 CI도 실행 안 함 (최적화됨)
scripts/** → 어떤 CI도 실행 안 함
environments/** → terraform-validate + policy-check 실행
policies/**  → policy-check만 실행
```

### concurrency 설정

동일 PR에서 새 커밋이 push되면 이전 실행이 자동 취소됩니다:

```yaml
concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true
```

---

## 자주 발생하는 파이프라인 실패 원인과 해결법

### 1. `tofu fmt` 실패

**원인**: IDE의 자동 포맷 설정 없이 커밋

**해결**:
```bash
# pre-commit hook 설정 (권장)
cat > .git/hooks/pre-commit << 'EOF'
#!/bin/bash
tofu fmt -recursive -check || { echo "tofu fmt 실패. tofu fmt -recursive 실행 후 재커밋하세요."; exit 1; }
EOF
chmod +x .git/hooks/pre-commit
```

### 2. OPA 테스트 실패 — `undefined ref`

**원인**: Rego 패키지명 불일치 또는 입력 데이터 구조 변경

**해결**:
```bash
# 입력 데이터 구조 확인
tofu show -json plan.tfplan | jq '.resource_changes[0]'
# Rego 파일의 input 참조 경로 재확인
opa eval -d policies/opa/security.rego -i /tmp/tfplan.json 'data.terraform.security.deny'
```

### 3. Kyverno 정책 검증 실패 — `image not from allowed registry`

**원인**: 외부 레지스트리 이미지 사용

**해결**:
```yaml
# 올바른 이미지 참조
image: registry.example.com/<팀>/<이미지>:<태그>
# 또는 SCR
image: <scr-endpoint>/<경로>:<태그>
```

### 4. Conftest 실패 — `region not allowed`

**원인**: `kr-west1`, `kr-east1` 이외의 리전 사용

**해결**:
```hcl
# 허용 리전만 사용
variable "region" {
  default = "kr-west1"  # 또는 kr-east1
}
```

### 5. `argocd-sync` 실패 — `connection refused`

**원인**: `ARGOCD_SERVER` 시크릿 미설정 또는 네트워크 접근 불가

**해결**:
1. GitHub Secrets에서 `ARGOCD_SERVER` 확인
2. GitHub Actions runner에서 Argo CD 서버 접근 가능 여부 확인
3. Argo CD 서버가 공개 IP를 가지거나 self-hosted runner 사용 필요

### 6. `security-scan` 실패 — Checkov 위반

**원인**: SCP 정책 위반 (privileged container, missing labels 등)

**해결**:
```bash
# 로컬에서 Checkov 실행
pip install checkov
checkov -d environments/ --framework terraform

# 특정 체크 건너뜀 (정당한 이유가 있을 때만)
# checkov:skip=CKV_K8S_28:SCP 특화 정책으로 대체
```

### 7. TFLint 실패 — `Invalid instance type`

**원인**: SCP 서버 타입 형식 오류

**해결**:
```hcl
# 올바른 형식: s1v{cpu}m{mem}
server_type = "s1v2m4"   # O
server_type = "s1.large"  # X (AWS 형식 사용 금지)
```

### 8. Argo CD 동기화 후 앱이 `OutOfSync` 상태 유지

**원인**: Kustomize 빌드 오류 또는 매니페스트 렌더링 실패

**해결**:
```bash
# 로컬에서 Kustomize 빌드 확인
kubectl kustomize app-manifests/overlays/staging/

# Argo CD에서 상세 오류 확인
argocd app get <앱명> --show-operation
argocd app logs <앱명>
```

---

## 배포 태그 버전 관리

### 버전 형식 (Semantic Versioning)

```
v<MAJOR>.<MINOR>.<PATCH>[-rc.<N>]

예시:
v1.0.0-rc.1   첫 번째 RC
v1.0.0-rc.2   RC 수정 버전
v1.0.0        정식 릴리스
v1.1.0-rc.1   마이너 업데이트 RC
```

### 태그 관리 명령어

```bash
# 현재 태그 목록 확인
git tag -l | sort -V

# 이전 태그와의 변경 내용 확인
git log v1.1.0..v1.2.0 --oneline

# 잘못된 태그 삭제 (원격 포함)
git tag -d v1.2.0-rc.1
git push origin :refs/tags/v1.2.0-rc.1

# 특정 커밋에 태그 생성
git tag -a v1.2.0 <커밋해시> -m "release: v1.2.0"
```

---

## Argo CD 동기화 정책 요약

| 환경 | Auto-Sync | Prune | Self-Heal | 배포 트리거 |
|------|-----------|-------|-----------|------------|
| dev | 활성 | 활성 | 활성 | 자동 (main 머지 후 Argo CD 감지) |
| staging | 활성 | 활성 | 활성 | RC 태그 (`v*.*.*-rc.*`) |
| prod | 비활성 | 수동 | 비활성 | 정식 태그 (`v*.*.*`) + 수동 승인 |

---

## 참고 링크

- [워크플로우 README](.github/workflows/README.md) — CI/CD 워크플로우 상세
- [스크립트 가이드](../../scripts/README.md) — 운영 스크립트 사용법
- [정책 개발 가이드](policy-development-guide.md) — OPA/Kyverno 정책 작성 방법
- [트러블슈팅 가이드](troubleshooting-guide.md) — 장애 대응
- [SCP Provider 가이드](scp-provider-guide.md) — SCP Terraform 리소스 참조
