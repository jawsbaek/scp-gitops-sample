<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 -->

# scripts/ — 부트스트랩 및 운영 자동화

## Purpose

SCP SKE 클러스터 부트스트랩, 초기화, 일상 운영을 자동화하는 Bash 스크립트입니다.
환경(dev/staging/prod)별로 구분된 구성과 공통 라이브러리를 제공합니다.

## Key Files

| 파일 | 역할 | 사용 시기 |
|------|------|----------|
| `bootstrap.sh` | 클러스터 기본 구성 (네임스페이스, StorageClass, CoreDNS) | 클러스터 신규 생성 후 |
| `bootstrap-helm-charts.sh` | Helm 차트 설치 (OpenBao, cert-manager, Istio) | 부트스트랩 이후 |
| `bootstrap-openbao.sh` | OpenBao 시크릿 엔진 초기화 | OpenBao 설치 후 |
| `install-argocd.sh` | Argo CD 설치 및 초기화 | 클러스터 부트스트랩 완료 후 |
| `init-vault.sh` | Vault/OpenBao 인증 및 정책 설정 | 시크릿 관리 초기화 시 |
| `cnpg-init.sh` | CloudNative PostgreSQL 오퍼레이터 초기화 | DB 클러스터 생성 전 |
| `seed-secrets.sh` | OpenBao에 앱 시크릿 입력 (dev 환경) | 개발 환경 구성 시 |
| `mirror-images.sh` | Harbor에 이미지 미러링 | 폐쇄 네트워크 배포 시 |
| `health-check.sh` | 클러스터 헬스 체크 | 운영 중 주기적 점검 |
| `find-impact.sh` | 파일 변경 영향범위 분석 | PR 리뷰 시 |
| `pre-commit-impact.sh` | git hook으로 자동 실행 | commit 전 영향범위 검증 |

### 디렉토리별 스크립트

**lib/ — 공용 라이브러리**

| 파일 | 역할 |
|------|------|
| `prerequisites.sh` | 필수 도구 확인 (kubectl, tofu, opa 등) |
| `ske-kubeconfig.sh` | SKE 클러스터 kubeconfig 설정 |

**day2/ — 운영 자동화**

| 파일 | 역할 | 실행 빈도 |
|------|------|----------|
| `backup-vault.sh` | OpenBao 백업 | 주 1회 또는 배포 전 |
| `rotate-secrets.sh` | 시크릿 로테이션 | 월 1회 |
| `cluster-health-check.sh` | 클러스터 리소스 점검 | 일 1회 |

## For AI Agents

### Working In This Directory

**스크립트 실행 순서 (클러스터 신규 구성):**

```bash
# 1. 사전 요구사항 확인
./scripts/lib/prerequisites.sh

# 2. kubeconfig 설정
source ./scripts/lib/ske-kubeconfig.sh
setup_kubeconfig dev

# 3. 클러스터 부트스트랩 (네임스페이스, StorageClass, CoreDNS)
./scripts/bootstrap.sh

# 4. Helm 차트 설치 (OpenBao, cert-manager, Istio)
./scripts/bootstrap-helm-charts.sh

# 5. OpenBao 초기화
./scripts/bootstrap-openbao.sh

# 6. Argo CD 설치
./scripts/install-argocd.sh

# 7. CNPG 초기화 (DB 클러스터 생성 전)
./scripts/cnpg-init.sh

# 8. 앱 시크릿 입력 (dev 환경만)
./scripts/seed-secrets.sh
```

**Makefile 통합:**

```bash
# make 대신 /usr/bin/make 사용 (zsh autoload 충돌 방지)
/usr/bin/make bootstrap ENV=dev      # 부트스트랩 실행
/usr/bin/make health-check ENV=dev   # 헬스 체크
/usr/bin/make find-impact             # 영향범위 분석
```

### Testing Requirements

**스크립트 안전성 검증:**

```bash
# ShellCheck로 문법 검사
shellcheck scripts/*.sh scripts/lib/*.sh scripts/day2/*.sh

# 드라이런 모드 (실제 변경 없이 검증)
# 대부분의 스크립트는 -d (--dry-run) 플래그 지원
./scripts/bootstrap.sh --dry-run
./scripts/mirror-images.sh --dry-run
```

**정책 준수 검증:**

- [ ] 모든 스크립트에 `#!/usr/bin/env bash`, `set -euo pipefail`
- [ ] 민감 정보(API 키, 비밀번호)는 환경변수만 사용
- [ ] 하드코딩된 자격증명 없음
- [ ] kubeconfig 경로는 `$HOME/.kube/config` 사용
- [ ] 에러 처리: 실패 시 명확한 메시지 + 종료 코드

### Common Patterns

**1. 환경별 구성 로드 (lib/prerequisites.sh 패턴)**

```bash
#!/usr/bin/env bash
set -euo pipefail

ENV="${ENV:-dev}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 환경별 설정
case "$ENV" in
  dev|staging|prod)
    echo "ENV: $ENV"
    ;;
  *)
    echo "Unknown ENV: $ENV"
    exit 1
    ;;
esac
```

**2. 필수 도구 확인 (prerequisites.sh)**

```bash
check_prerequisites() {
  local tools=(kubectl tofu opa conftest jq)
  for tool in "${tools[@]}"; do
    if ! command -v "$tool" &>/dev/null; then
      echo "Error: $tool not found"
      exit 1
    fi
  done
}
```

**3. kubeconfig 설정 (ske-kubeconfig.sh 패턴)**

```bash
setup_kubeconfig() {
  local env=$1
  local kubeconfig="$HOME/.kube/config"
  
  if [ ! -f "$kubeconfig" ]; then
    # SKE 클러스터에서 kubeconfig 다운로드
    # (SCP API 호출로 받아옴)
    echo "Fetching kubeconfig for $env..."
  fi
  
  export KUBECONFIG="$kubeconfig"
}
```

**4. 에러 처리 및 로깅**

```bash
log_info() { echo "[INFO] $*"; }
log_error() { echo "[ERROR] $*" >&2; }
log_warn() { echo "[WARN] $*" >&2; }

# 함수 종료 시 정리 작업
cleanup() {
  log_info "Cleanup..."
  # 임시 파일 삭제 등
}
trap cleanup EXIT
```

**5. 멱등성 (Idempotency)**

```bash
# ✅ 올바른 패턴 (이미 적용되어 있으면 무시)
kubectl apply -k cluster-services/namespaces/overlays/"${ENV}"

# ❌ 위험한 패턴 (매번 재생성)
kubectl delete -k cluster-services/namespaces/overlays/"${ENV}"
kubectl apply -k cluster-services/namespaces/overlays/"${ENV}"
```

## Dependencies

| 도구 | 역할 | 설치 방법 |
|------|------|----------|
| bash 4+ | 스크립트 실행 | 기본 포함 |
| kubectl | K8s 클러스터 관리 | `brew install kubectl` |
| tofu | Terraform 배포 | `brew install opentofu` |
| jq | JSON 처리 | `brew install jq` |
| opa | OPA 정책 검증 | `brew install opa` |
| conftest | Terraform 검증 | `brew install conftest` |
| helm | Helm 차트 배포 | `brew install helm` |

## 스크립트 추가 시 체크리스트

- [ ] Bash shebang: `#!/usr/bin/env bash`
- [ ] 안전 설정: `set -euo pipefail`
- [ ] 에러 처리: `trap cleanup EXIT` 및 명확한 에러 메시지
- [ ] 환경변수 검증: `${VAR:?에러 메시지}`
- [ ] 로깅: `log_info`, `log_error` 함수 사용
- [ ] ShellCheck 검증: `shellcheck scripts/yourscript.sh`
- [ ] kubeconfig: `$HOME/.kube/config` 사용
- [ ] 멱등성: 여러 번 실행해도 결과 동일
- [ ] 민감 정보: 환경변수만 사용, 하드코딩 금지

## 참고 자료

- `../AGENTS.md` — 루트 컨텍스트
- `./day2/AGENTS.md` — 운영 자동화 상세 가이드
- `./lib/AGENTS.md` — 라이브러리 함수 문서
- `../Makefile` — 스크립트 래퍼
