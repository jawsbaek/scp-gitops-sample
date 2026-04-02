# Environments — SCP 인프라 환경 관리

Samsung Cloud Platform(SCP) 기반 인프라를 **dev / staging / prod** 세 환경으로 분리하여 관리합니다.
각 환경은 동일한 OpenTofu 코드(`main.tf`, `variables.tf` 등)를 공유하고, 환경별 차이는 `{env}.tfvars`로 주입합니다.

---

## 디렉토리 구조

```
environments/
├── backend.tf          # S3 백엔드 공통 설정 (SCP Object Storage)
├── providers.tf        # SCP Provider v2 공통 설정
├── variables.tf        # 모든 환경에서 공유하는 변수 선언
├── main.tf             # 공통 메인 — modules/environment 호출
├── data.tf             # 이미지/엔진 버전 동적 조회 Data Source
├── outputs.tf          # 배포 후 참조용 출력값
├── dev.tfvars          # 개발 환경 설정값
├── staging.tfvars      # 스테이징 환경 설정값
└── prod.tfvars         # 프로덕션 환경 설정값
```

> 환경별 하위 디렉토리(`dev/`, `staging/`, `prod/`)는 향후 멀티-워크스페이스 확장 예약 공간입니다.
> 현재는 단일 루트 모듈 + `-var-file` 방식으로 운영합니다.

---

## 환경별 차이점 비교

### 네트워크 구성

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| VPC CIDR | `10.10.0.0/16` | `10.20.0.0/16` | `10.30.0.0/16` |
| 가용 영역 | 단일 AZ (kr-west1a) | 멀티 AZ (KR-1a, KR-1b) | 멀티 AZ (KR-1a, KR-1b) |
| 퍼블릭 서브넷 수 | 1개 | 2개 | 2개 |
| 프라이빗 서브넷 수 | 2개 (K8s, DB) | 5개 (K8s×2, DB×2, Proxy) | 5개 (K8s×2, DB×2, Proxy) |
| Proxy 서브넷 | 없음 (SCP 쿼터 제한) | 있음 (`10.20.30.0/24`) | 있음 (`10.30.30.0/24`) |
| NAT Gateway | 비활성화 | 활성화 | 활성화 |
| Proxy NAT Gateway | 비활성화 | 활성화 | 활성화 |

### 고가용성 및 보안

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| DB HA | `false` | `true` | `true` |
| 방화벽 (`create_firewall`) | `true` | `false` | `true` |
| 삭제 방지 (`enable_deletion_protection`) | `false` | `false` | `true` |
| 외부 접근 CIDR | 사무실·테스트 IP | `0.0.0.0/0` (임시) | `0.0.0.0/0` ⚠️ WAF/CDN으로 교체 필요 |
| 추가 태그 | — | — | `Criticality: high` |

### SKE 클러스터 노드 풀

| 노드 풀 | dev | staging | prod |
|---------|-----|---------|------|
| system-pool | 1노드 / s1v8m16 | 2노드 / s1v4m8 | 3노드 / s1v8m16 |
| app-pool | 1~4노드 / s1v8m16 (오토스케일) | 2~6노드 / s1v8m16 (오토스케일) | 3~10노드 / s1v8m16 (오토스케일) |
| signoz-pool | 1노드 / s1v8m16 | 1노드 / s1v8m16 | 2노드 / s1v8m16 |
| ai-pool | — | 1~4노드 / s1v8m16 (오토스케일) | 2~8노드 / s1v8m16 (오토스케일) |
| batch-pool | — | — | 0~5노드 / s1v16m32 (scale-to-zero) |

### 데이터베이스 (SCP DBaaS — `enable_epas/redis=true` 시 생성)

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| EPAS 사양 | `db.m1.large` (기본값) | `db.m1.xlarge` | `db.m1.2xlarge` |
| EPAS 스토리지 | 100 GB | 200 GB | 500 GB |
| EPAS 백업 보존 | 3일 | 7일 | 14일 |
| Redis 사양 | `db.r1.large` (기본값) | `db.r1.xlarge` | `db.r1.2xlarge` |
| Redis 백업 보존 | 1일 | 3일 | 7일 |

> **기본 전략**: `enable_epas = false`, `enable_redis = false` — SCP DBaaS 대신 K8s 위의 CNPG(CloudNativePG) + Redis Operator를 사용합니다.

### VM 서버 타입

| VM | dev | staging | prod |
|----|-----|---------|------|
| Bastion | `s1v4m8` | (기본값 `s1v2m4`) | (기본값 `s1v2m4`) |
| Squid Proxy | `s1v2m4` | (기본값 `s1v2m4`) | `s1.xlarge` ⚠️ |

---

## 환경별 배포 절차

### 전제 조건

```bash
# 필수 환경변수 (~/.claude/settings.json env 섹션 또는 셸에서 설정)
export SCP_TF_ACCESS_KEY="<SCP 액세스 키>"
export SCP_TF_SECRET_KEY="<SCP 시크릿 키>"
export TF_VAR_db_admin_password="<DB 관리자 비밀번호>"
```

### 1단계: 개발(dev) 배포

개발 환경은 단일 AZ, HA 비활성화로 비용을 최소화합니다.
Argo CD 동기화는 **자동**입니다.

```bash
# 1. 초기화 (처음 또는 provider 변경 시)
/usr/bin/make init ENV=dev

# 2. 플랜 확인
/usr/bin/make plan ENV=dev

# 3. 정책 검증
/usr/bin/make conftest-check ENV=dev

# 4. 적용
/usr/bin/make apply ENV=dev

# 5. 출력값 확인
/usr/bin/make output ENV=dev
```

### 2단계: 스테이징(staging) 배포

스테이징은 프로덕션과 동일한 멀티 AZ 구성으로 최종 검증을 수행합니다.
Argo CD 동기화는 **자동**이며, 배포 태그는 `v*.*.*-rc.*` 형식입니다.

```bash
/usr/bin/make init ENV=staging
/usr/bin/make plan ENV=staging
/usr/bin/make conftest-check ENV=staging
/usr/bin/make apply ENV=staging
```

> 스테이징 배포 전 반드시 dev에서 충분히 검증하세요.

### 3단계: 프로덕션(prod) 배포

프로덕션은 **수동 승인**이 필수입니다. Argo CD 동기화도 수동 승인 후 진행됩니다.
배포 태그는 `v*.*.*` 형식입니다.

```bash
/usr/bin/make init ENV=prod
/usr/bin/make plan ENV=prod

# 플랜 결과를 팀 전체가 검토한 후 적용
/usr/bin/make apply ENV=prod
```

> `enable_deletion_protection = true`로 설정된 prod 환경의 핵심 리소스(VPC, 클러스터, DB)는
> `prevent_destroy = true` lifecycle이 적용되어 있어 실수로 삭제되지 않습니다.

---

## 자격증명 관리

### 원칙

- 자격증명은 코드에 **절대 하드코딩 금지**.
- `~/.claude/settings.json`의 `env` 섹션 또는 CI/CD 시크릿으로만 관리합니다.

### 환경변수 매핑

| 환경변수 | 용도 | 주입 경로 |
|---------|------|----------|
| `SCP_TF_ACCESS_KEY` | SCP Provider 인증 + S3 백엔드 | `~/.claude/settings.json` / CI 시크릿 |
| `SCP_TF_SECRET_KEY` | SCP Provider 인증 + S3 백엔드 | `~/.claude/settings.json` / CI 시크릿 |
| `TF_VAR_db_admin_password` | DB 관리자 비밀번호 | `~/.claude/settings.json` / CI 시크릿 |
| `TF_VAR_harbor_admin_password` | Harbor admin 비밀번호 (선택) | CI 시크릿 |

Makefile은 `SCP_TF_ACCESS_KEY → AWS_ACCESS_KEY_ID`, `SCP_TF_SECRET_KEY → AWS_SECRET_ACCESS_KEY`로 자동 매핑합니다.

### CI/CD 시크릿 설정 (GitHub Actions)

```yaml
# .github/workflows/terraform-validate.yaml 참고
env:
  AWS_ACCESS_KEY_ID: ${{ secrets.SCP_TF_ACCESS_KEY }}
  AWS_SECRET_ACCESS_KEY: ${{ secrets.SCP_TF_SECRET_KEY }}
  TF_VAR_db_admin_password: ${{ secrets.TF_VAR_DB_ADMIN_PASSWORD }}
```

---

## 상태 파일 위치 및 관리

### 백엔드 구성

상태 파일은 SCP Object Storage(S3 호환)에 저장됩니다.

| 항목 | 값 |
|------|----|
| 엔드포인트 | `https://object-store.kr-west1.example-cloud.com` |
| 버킷 이름 | `scp-gitops-tfstate-{env}` |
| 상태 파일 키 | `{env}/terraform.tfstate` |
| 암호화 | AES256 (`encrypt = true`, `sse_algorithm = "AES256"`) |
| 접근 방식 | S3 Path-style (`use_path_style = true`) |

### 환경별 상태 파일 경로

| 환경 | 버킷 | 키 |
|------|------|----|
| dev | `scp-gitops-tfstate-dev` | `dev/terraform.tfstate` |
| staging | `scp-gitops-tfstate-staging` | `staging/terraform.tfstate` |
| prod | `scp-gitops-tfstate-prod` | `prod/terraform.tfstate` |

### 상태 파일 확인

```bash
# 현재 상태 리소스 목록 확인
/usr/bin/make state-list ENV=dev

# 특정 리소스 상태 확인
cd environments && \
  AWS_ACCESS_KEY_ID="$SCP_TF_ACCESS_KEY" \
  AWS_SECRET_ACCESS_KEY="$SCP_TF_SECRET_KEY" \
  tofu state show module.environment.samsungcloudplatformv2_vpc.main
```

### 상태 파일 잠금 (State Locking)

SCP Object Storage는 DynamoDB 방식의 상태 잠금을 지원하지 않습니다.
동시 `apply` 실행을 방지하기 위해 **CI/CD concurrency 제어**를 활용합니다:

```yaml
concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true
```

---

## 주요 파일 설명

### `backend.tf`

SCP Object Storage(S3 호환) 백엔드 공통 설정.
버킷명과 키는 `make init ENV=<env>` 실행 시 `-backend-config`로 동적 주입됩니다.

### `providers.tf`

SCP Provider v2(`samsungcloudplatformv2` v3.1.7) 설정.
OpenTofu >= 1.11.0 필요.

### `variables.tf`

세 환경에서 공유하는 모든 변수 선언.
리전 허용 목록 검증(`kr-west1`, `kr-east1`만 허용)이 포함됩니다.

### `main.tf`

`modules/environment` 모듈을 호출하는 진입점.
이미지 ID 자동 탐지 및 폴백 로직, 프로덕션 삭제 방지 가드(`prod_guard`)를 포함합니다.

### `data.tf`

- Ubuntu 24.04 이미지 동적 조회 (미탐지 시 고정 ID로 폴백)
- EPAS / Redis 엔진 버전 동적 조회
- SKE 지원 Kubernetes 버전 목록 조회

### `outputs.tf`

배포 완료 후 참조하는 출력값:
- VPC ID / CIDR / 서브넷 ID
- SKE 클러스터 ID / 이름 / K8s 버전
- EPAS / Redis 엔드포인트 및 포트
- 보안 그룹 ID 목록
- Bastion Public IP

---

## 자주 쓰는 명령어

```bash
# 전체 명령어 목록
/usr/bin/make help

# 초기화
/usr/bin/make init ENV=dev

# 플랜 (변경 사항 미리 확인)
/usr/bin/make plan ENV=staging

# 적용
/usr/bin/make apply ENV=prod

# 출력값 확인
/usr/bin/make output ENV=dev

# 포맷 검사
/usr/bin/make fmt

# 유효성 검사
/usr/bin/make validate ENV=dev

# Conftest 정책 검증
/usr/bin/make conftest-check ENV=dev
```

> zsh의 `make` autoload 충돌로 인해 Claude Code 세션에서는 반드시 `/usr/bin/make`를 사용하세요.

---

## 참고 자료

- [SCP Provider v2 문서](https://registry.terraform.io/providers/SamsungSDSCloud/samsungcloudplatformv2/latest/docs)
- [OpenTofu 공식 문서](https://opentofu.org/docs/)
- [modules/environment/README.md](../modules/environment/README.md) — 환경 모듈 상세
- [docs/guides/image-id-guide.md](../docs/guides/image-id-guide.md) — SCP 이미지 ID 조회 방법
