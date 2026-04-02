<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 -->

# .claude/ — Claude Code 에이전트 및 스킬 설정

## Purpose

Claude Code 에이전트(impact-reviewer, scp-reviewer)와 커스텀 스킬, 명령어를 정의하는 디렉토리입니다.
SCP GitOps 프로젝트의 특화된 검증, 리뷰, 보안 분석 작업을 자동화합니다.

## Directory Structure

```
.claude/
├── agents/                          # 커스텀 에이전트
│   ├── impact-reviewer.md           # 파일 변경 영향범위 분석
│   ├── scp-reviewer.md              # SCP 보안 정책 검토
│   └── AGENTS.md
│
├── commands/                        # 커스텀 명령어 (/project:xxx)
│   ├── validate.md                  # /project:validate
│   ├── plan.md                      # /project:plan
│   ├── security-check.md            # /project:security-check
│   ├── review-impact.md             # /project:review-impact
│   └── AGENTS.md
│
├── skills/                          # 커스텀 스킬
│   └── scp-terraform-provider-iac/  # SCP Provider IaC 패턴
│       └── SKILL.md
│
├── dependency-map.json              # 파일 의존성 맵
├── settings.json                    # Claude Code 설정
└── AGENTS.md                        # 이 파일
```

## Key Files

| 파일 | 역할 | 트리거 |
|------|------|--------|
| `agents/impact-reviewer.md` | 변경 파일 영향범위 분석 | `/project:review-impact` 또는 PR 자동 |
| `agents/scp-reviewer.md` | SCP 보안 정책 준수 검토 | `/project:security-check` |
| `commands/validate.md` | IaC 포맷 및 문법 검증 | `/project:validate` |
| `commands/plan.md` | Terraform plan 실행 및 분석 | `/project:plan` |
| `skills/scp-terraform-provider-iac/SKILL.md` | SCP Provider v2 IaC 패턴 | `/scp-terraform-provider-iac` |

## 에이전트 및 명령어 설명

### 1. impact-reviewer (영향범위 분석)

**역할**: 파일 변경 시 영향받는 모든 상위 리소스 분석

**사용 명령:**

```bash
/project:review-impact
# 또는
claude-code: review-impact
```

**분석 대상:**

- 변경된 모듈 → 해당 모듈 사용 환경
- 변경된 정책 → 영향받는 K8s 리소스
- 변경된 스크립트 → 호출 Makefile, 워크플로우

**출력 예시:**

```
파일 변경 영향범위 분석
=======================

변경 파일:
- modules/vpc/main.tf
- modules/vpc/variables.tf

영향받는 환경:
1. environments/dev/main.tf
   - vpc 모듈 호출 (line 12-15)
   - 변수: vpc_cidr_block, enable_nat_gateway

2. environments/staging/main.tf
   - vpc 모듈 호출 (line 8-11)
   - 변수: vpc_cidr_block

3. environments/prod/main.tf
   - vpc 모듈 호출 (line 15-18)
   - 변수: vpc_cidr_block, enable_nat_gateway

권장 검증:
- [ ] dev 환경 tofu plan 실행
- [ ] staging 환경 tofu plan 실행
- [ ] prod 환경 tofu plan 실행
```

### 2. scp-reviewer (SCP 보안 정책 검토)

**역할**: SCP 보안 정책(CLAUDE.md) 준수 여부 검토

**사용 명령:**

```bash
/project:security-check
# 또는
claude-code: security-check
```

**검사 항목:**

```
SCP 보안 정책 검토
================

✅ 자격증명 하드코딩 체크
  - 파일: modules/database/main.tf
  - 결과: PASS (환경변수 사용)

❌ 허용 리전 체크
  - 파일: environments/prod/main.tf (line 42)
  - 문제: 리전 'us-east-1' 사용 (금지됨)
  - 수정: kr-west1 또는 kr-east1 사용

✅ 이미지 레지스트리 체크
  - 파일: app-manifests/app-*/deployment.yaml
  - 결과: PASS (harbor.scp.internal 사용)

⚠️ 권장 사항
  - pods에 readOnlyRootFilesystem: true 추가
```

### 3. validate (IaC 검증)

**역할**: Terraform 포맷, 문법, 유효성 검증

**사용:**

```bash
/project:validate
```

**실행 단계:**

```bash
tofu fmt -recursive -check -diff
tofu validate
tflint
```

### 4. plan (Terraform Plan)

**역할**: 환경별 변경 사항 미리보기

**사용:**

```bash
/project:plan ENV=dev
/project:plan ENV=staging
/project:plan ENV=prod
```

**출력:**

```
OpenTofu Plan Summary
====================

Environment: dev
Resources to add: 3
Resources to modify: 1
Resources to destroy: 0

Changes:
- aws_vpc.main (new)
- aws_subnet.private[0] (new)
- aws_security_group.web (new)
- aws_instance.bastion (update)
```

### 5. scp-terraform-provider-iac (스킬)

**역할**: SCP Terraform Provider v2 IaC 패턴 및 예제

**사용:**

```bash
/scp-terraform-provider-iac
```

**포함 내용:**

- Provider 설정 (account_id 오류 방지)
- 서버 타입 형식 (s1v2m4, db1v4m8)
- 리전 설정 (kr-west1, kr-east1)
- 보안 그룹 for_each 패턴
- 상태 파일 백엔드 설정

## For AI Agents

### Working In This Directory

**에이전트 커스터마이징:**

```markdown
# .claude/agents/my-agent.md

> 이 파일은 Claude Code 에이전트 정의입니다.

## Role
에이전트가 수행할 역할 설명

## When to Use
언제 이 에이전트를 호출할 것인가

## Instructions
상세 지시사항
```

**명령어 추가:**

```markdown
# .claude/commands/my-command.md

> 사용: /project:my-command [ARGS]

## Purpose
명령어 목적

## How It Works
동작 방식

## Example
/project:my-command ENV=dev
```

**스킬 추가:**

```
.claude/skills/my-skill/
├── SKILL.md
└── examples/
    └── example-1.tf
```

### Testing Requirements

**에이전트 테스트:**

```bash
# impact-reviewer 테스트 (파일 변경 후)
git add modules/vpc/main.tf
/project:review-impact

# scp-reviewer 테스트 (정책 위반 파일 추가 후)
echo 'region = "us-east-1"' >> test.tf
/project:security-check
```

**명령어 테스트:**

```bash
# validate 테스트
/project:validate

# plan 테스트
/project:plan ENV=dev
```

### Common Patterns

**1. 파일 의존성 맵 (dependency-map.json)**

```json
{
  "modules/vpc/main.tf": {
    "references": [
      "modules/security/main.tf",
      "modules/bastion/main.tf"
    ],
    "referenced_by": [
      "environments/dev/main.tf",
      "environments/staging/main.tf",
      "environments/prod/main.tf"
    ]
  }
}
```

**2. 보안 정책 검증 (CLAUDE.md 기반)**

```markdown
# .claude/agents/scp-reviewer.md

## 검사 항목

### 자격증명 정책
- [ ] 환경변수만 사용 (코드 하드코딩 금지)
- [ ] SCP_TF_ACCESS_KEY, SCP_TF_SECRET_KEY 사용

### 리전 정책
- [ ] kr-west1, kr-east1만 허용
- [ ] 다른 리전 리소스 생성 금지

### 이미지 정책
- [ ] harbor.scp.internal만 허용
- [ ] latest 태그 금지
- [ ] Pod SecurityContext 필수
```

**3. 영향범위 분석 (impact-reviewer)**

```bash
# 변경된 파일 목록
git diff --name-only origin/main

# 각 파일의 의존성 추적
jq '.["modules/vpc/main.tf"]' .claude/dependency-map.json

# 영향받는 모든 파일 출력
```

## Dependencies

| 의존성 | 역할 |
|--------|------|
| dependency-map.json | 파일 의존성 추적 |
| CLAUDE.md | 보안 정책 기준 |
| Makefile | 명령어 래퍼 |
| git | 파일 변경 추적 |

## 에이전트/명령어 추가 시 체크리스트

- [ ] 역할 명확히 정의 (Role 섹션)
- [ ] 사용 시기 명시 (When to Use)
- [ ] 상세 지시사항 작성 (Instructions)
- [ ] 예제 코드 포함 (Example)
- [ ] 의존성 문서화
- [ ] 로컬 테스트 실행
- [ ] 보안 정책 준수 검증

## 참고 자료

- `./agents/AGENTS.md` — 에이전트 상세 가이드
- `./commands/AGENTS.md` — 명령어 상세 가이드
- `../CLAUDE.md` — 프로젝트 보안 정책
- `../AGENTS.md` — 루트 컨텍스트
