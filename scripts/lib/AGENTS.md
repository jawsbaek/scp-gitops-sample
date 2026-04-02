<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 -->

# scripts/lib/ — 공용 라이브러리 함수

## Purpose

부트스트랩 및 운영 스크립트에서 공유하는 공용 Bash 함수와 유틸리티입니다.
환경 설정, kubeconfig 로드, 사전 요구사항 확인 등 반복되는 작업을 중앙화합니다.

## Key Files

| 파일 | 제공 함수 | 역할 |
|------|----------|------|
| `prerequisites.sh` | `check_prerequisites()` | 필수 도구(kubectl, tofu, opa 등) 확인 |
| `ske-kubeconfig.sh` | `setup_kubeconfig()` | SKE 클러스터 kubeconfig 설정 및 로드 |

## prerequisites.sh — 필수 도구 확인

### 확인 항목

```bash
check_prerequisites
```

아래 도구의 설치 여부를 확인합니다:

| 도구 | 버전 확인 | 용도 |
|------|---------|------|
| `kubectl` | v1.28+ | K8s 클러스터 관리 |
| `tofu` | 1.8.8+ | OpenTofu (IaC 배포) |
| `opa` | v0.66.0+ | OPA 정책 검증 |
| `conftest` | v0.58.0+ | Terraform 정책 검증 |
| `helm` | v3.12+ | Helm 차트 배포 |
| `jq` | 1.6+ | JSON 처리 |
| `aws` | 2.0+ | AWS CLI (S3 백엔드) |
| `git` | 2.0+ | Git 버전 관리 |

### 사용 예

```bash
#!/usr/bin/env bash
source scripts/lib/prerequisites.sh

check_prerequisites
```

### 확장 패턴

```bash
# 특정 도구만 확인
check_tool kubectl "v1.28"
check_tool tofu "1.8.8"

# 환경변수 검증
check_env_var "SCP_TF_ACCESS_KEY"
check_env_var "AWS_ACCESS_KEY_ID"
```

## ske-kubeconfig.sh — SKE 클러스터 kubeconfig 설정

### 함수: `setup_kubeconfig()`

```bash
setup_kubeconfig <ENV>
```

SCP SKE 클러스터의 kubeconfig를 다운로드하고 로드합니다.

**인자:**

| 인자 | 값 | 설명 |
|------|-----|------|
| `ENV` | dev / staging / prod | 대상 환경 |

**예시:**

```bash
source scripts/lib/ske-kubeconfig.sh

# dev 클러스터 kubeconfig 설정
setup_kubeconfig dev

# 이후 kubectl 자동으로 dev 클러스터 사용
kubectl get nodes
```

### 동작 방식

1. **kubeconfig 존재 확인**: `$HOME/.kube/config`
2. **SCP API 호출**: 클러스터 정보 조회
3. **인증서 다운로드**: kubeconfig 파일 생성
4. **컨텍스트 설정**: `kubectl config use-context`

### 환경 변수

```bash
# SCP SKE 클러스터 정보
SCP_CLUSTER_ID_DEV="cls-xxxxx"
SCP_CLUSTER_ID_STAGING="cls-yyyyy"
SCP_CLUSTER_ID_PROD="cls-zzzzz"

# SCP API 엔드포인트
SCP_API_ENDPOINT="https://api.scp.internal"

# 인증 정보 (prerequisites.sh에서 검증)
SCP_TF_ACCESS_KEY="..."
SCP_TF_SECRET_KEY="..."
```

## For AI Agents

### Working In This Directory

**라이브러리 추가 시 패턴:**

```bash
# ✅ 올바른 패턴: 함수명과 로직이 명확
log_info() {
  echo "[$(date +'%Y-%m-%d %H:%M:%S')] [INFO] $*"
}

log_error() {
  echo "[$(date +'%Y-%m-%d %H:%M:%S')] [ERROR] $*" >&2
}

# ✅ 에러 처리 포함
check_tool() {
  local tool=$1
  if ! command -v "$tool" &>/dev/null; then
    log_error "$tool not found. Install it first."
    return 1
  fi
}
```

### Testing Requirements

**라이브러리 함수 테스트:**

```bash
# 직접 소싱 및 테스트
source scripts/lib/prerequisites.sh

# 함수 실행
if check_prerequisites; then
  echo "All tools available"
else
  echo "Some tools missing"
  exit 1
fi
```

**ShellCheck 검증:**

```bash
shellcheck scripts/lib/*.sh
```

### Common Patterns

**1. 함수 기본 구조**

```bash
#!/usr/bin/env bash
set -euo pipefail

# 색상 정의 (선택)
RED='\033[0;31m'
GREEN='\033[0;32m'
NC='\033[0m' # No Color

# 로깅 함수
log_info() {
  echo -e "${GREEN}[INFO]${NC} $*"
}

log_error() {
  echo -e "${RED}[ERROR]${NC} $*" >&2
}

# 도구 확인 함수
check_tool() {
  local tool=$1
  local version_check=$2
  
  if ! command -v "$tool" &>/dev/null; then
    log_error "$tool not installed"
    return 1
  fi
  
  if [ -n "$version_check" ]; then
    local installed=$($tool --version 2>&1 | head -1)
    log_info "$tool version: $installed"
  fi
  
  return 0
}
```

**2. 환경변수 검증**

```bash
# 필수 환경변수 확인
check_env_var() {
  local var=$1
  if [ -z "${!var:-}" ]; then
    log_error "$var is not set"
    return 1
  fi
  log_info "$var is set"
}

# 모든 필수 변수 확인
check_all_env_vars() {
  local required=(
    "SCP_TF_ACCESS_KEY"
    "SCP_TF_SECRET_KEY"
    "AWS_ACCESS_KEY_ID"
  )
  
  for var in "${required[@]}"; do
    check_env_var "$var" || return 1
  done
}
```

**3. 멱등성 보장**

```bash
setup_kubeconfig() {
  local env=$1
  local kubeconfig="$HOME/.kube/config"
  
  # 이미 설정되어 있으면 스킵
  if [ -f "$kubeconfig" ]; then
    log_info "kubeconfig already exists: $kubeconfig"
    return 0
  fi
  
  # 새로 설정
  log_info "Setting up kubeconfig for $env..."
  mkdir -p "$(dirname "$kubeconfig")"
  # ... 다운로드 로직
}
```

## 라이브러리 추가 시 체크리스트

- [ ] 함수명: `<verb>_<noun>` 패턴 (예: `check_tool`, `setup_kubeconfig`)
- [ ] 에러 처리: 실패 시 0 이상 반환값 및 명확한 메시지
- [ ] 로깅: `log_info`, `log_error`, `log_warn` 사용
- [ ] 멱등성: 여러 번 호출해도 안전
- [ ] ShellCheck: `shellcheck` 통과
- [ ] 문서: 함수 주석에 용도, 인자, 반환값 명시
- [ ] 테스트: `source` 및 함수 호출로 검증

## Dependencies

| 도구 | 사용처 |
|------|--------|
| `bash` 4+ | 스크립트 실행 |
| `curl` | SCP API 호출 (kubeconfig 다운로드) |
| `date` | 로깅 타임스탬프 |

## 참고 자료

- `../AGENTS.md` — 부트스트랩 스크립트
- `../day2/AGENTS.md` — 운영 스크립트
- `../../AGENTS.md` — 루트 컨텍스트
