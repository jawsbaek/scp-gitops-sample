# scripts/ 디렉토리 가이드

SCP SKE 클러스터 운영을 위한 쉘 스크립트 모음입니다.
모든 스크립트는 `Makefile`의 `make <명령>` 타깃으로 연결되어 있습니다.

---

## 디렉토리 구조

```
scripts/
├── lib/                        # 공통 라이브러리 (직접 실행 불가)
│   ├── prerequisites.sh        # 필수 CLI 도구 버전 검증 함수
│   └── ske-kubeconfig.sh       # SCP SKE kubeconfig 설정 함수
│
├── bootstrap.sh                # 클러스터 부트스트랩 오케스트레이터 (1단계)
├── install-argocd.sh           # Argo CD Helm 설치 (2단계)
├── bootstrap-openbao.sh        # OpenBao 초기화 및 정책 적용
├── init-vault.sh               # OpenBao/Vault 상세 초기화 (Kubernetes auth 포함)
├── seed-secrets.sh             # dev 환경 초기 시크릿 입력
├── bootstrap-helm-charts.sh    # Helm 차트 SCP CR OCI 미러링 및 Argo CD 등록
├── mirror-images.sh            # 컨테이너 이미지 SCR 미러링
├── cnpg-init.sh                # CloudNativePG 클러스터 상태 확인
├── health-check.sh             # 전체 스택 헬스 체크 (간이)
└── day2/                       # Day-2 운영 스크립트
    ├── cluster-health-check.sh # 상세 클러스터 헬스 체크
    ├── backup-vault.sh         # OpenBao Raft 스냅샷 백업
    └── rotate-secrets.sh       # ExternalSecret 수동 갱신
```

---

## 실행 전 공통 환경 설정

### 필수 CLI 도구

| 도구 | 최소 버전 | 설치 확인 |
|------|-----------|-----------|
| `kubectl` | 1.28+ | `kubectl version --client` |
| `helm` | 3.8+ | `helm version --short` |
| `tofu` | 1.8+ | `tofu version` |
| `bao` (OpenBao CLI) | 2.x | `bao version` |
| `argocd` CLI | 2.10+ | `argocd version --client` (선택) |
| `jq` | 1.6+ | `jq --version` |

### kubeconfig 설정

```bash
# SCP SKE 클러스터 kubeconfig 적용 (lib/ske-kubeconfig.sh 참조)
export KUBECONFIG=~/.kube/scp-<환경>-config

# 또는 make를 통해 자동 설정
/usr/bin/make bootstrap ENV=dev
```

### SCP 자격 증명 환경변수

```bash
export SCP_TF_ACCESS_KEY="<SCP Access Key>"
export SCP_TF_SECRET_KEY="<SCP Secret Key>"
export TF_VAR_db_admin_password="<DB 관리자 비밀번호>"
```

---

## 스크립트 상세 가이드

### `bootstrap.sh` — 클러스터 부트스트랩 (1단계)

SKE 클러스터 초기 설정을 순서대로 실행하는 오케스트레이터입니다.

**실행 순서**:
1. 필수 도구 확인 (`lib/prerequisites.sh`)
2. kubeconfig 설정 (`lib/ske-kubeconfig.sh`)
3. 네임스페이스 적용 (`cluster-services/namespaces/overlays/<ENV>`)
4. StorageClass 적용 (`cluster-services/storage`)
5. CoreDNS 커스터마이징 (`cluster-services/coredns`)

```bash
# 기본 실행 (dev 환경)
ENV=dev /usr/bin/make bootstrap

# 직접 실행
ENV=staging bash scripts/bootstrap.sh
```

**다음 단계**: `install-argocd.sh` 실행

---

### `install-argocd.sh` — Argo CD 설치 (2단계)

Helm을 통해 Argo CD를 설치하고 App-of-Apps 루트 Application을 적용합니다.

**사전 조건**:
- `bootstrap.sh` 완료 (argocd 네임스페이스 존재)
- GitLab 저장소 접근 토큰

```bash
# 환경변수 설정
export GITLAB_TOKEN="<GitLab Personal Access Token>"
export GITLAB_USER="argocd"           # 기본값: argocd

# 실행
ENV=dev /usr/bin/make argocd-install

# 직접 실행
ENV=prod ARGOCD_VERSION=7.7.5 bash scripts/install-argocd.sh
```

**환경별 values 파일**:
- dev/staging: `cluster-services/argocd/helm-values.yaml`
- prod: `cluster-services/argocd/helm-values-prod.yaml` (HA 구성)

**초기 admin 비밀번호 확인**:
```bash
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d && echo
```

---

### `bootstrap-openbao.sh` — OpenBao 초기화

OpenBao(Vault 오픈소스 포크)를 초기화하고 Kubernetes 인증 및 정책을 설정합니다.

**주의**: 초기화 키(unseal key)는 생성 즉시 안전한 곳에 백업해야 합니다.

```bash
# dev 환경 (Shamir unseal 자동 실행)
export BAO_ADDR="https://vault.example.com"
bash scripts/bootstrap-openbao.sh dev

# staging/prod 환경 (Auto Unseal 설정 후 실행)
bash scripts/bootstrap-openbao.sh staging
```

**실행 내용**:
1. OpenBao 초기화 (key-shares=5, key-threshold=3)
2. dev 환경: Shamir unseal 자동 실행 (3개 키 사용)
3. Kubernetes auth method 활성화 및 설정
4. Vault 정책 적용 (app-dev, platform, external-secrets)
5. 앱별 Kubernetes 역할 생성 (itop, umami, langraph-agent)
6. KV v2 시크릿 엔진 활성화

**다음 단계**: `seed-secrets.sh` 실행

---

### `init-vault.sh` — Vault 상세 초기화

`bootstrap-openbao.sh`의 상세 버전으로, Kubernetes auth 설정과 HCL 정책 파일 적용을 포함합니다.

```bash
# dev 환경
ENV=dev /usr/bin/make vault-init

# 직접 실행
ENV=staging bash scripts/init-vault.sh
```

**`bootstrap-openbao.sh`와의 차이**:
- `cluster-services/openbao/*.hcl` 정책 파일을 직접 읽어 적용
- `vault-auth-k8s.yaml` Kubernetes 역할 매니페스트 적용

---

### `seed-secrets.sh` — 초기 시크릿 입력

dev 환경의 초기 시크릿을 OpenBao KV에 입력합니다.

**경고**: 이 스크립트는 dev 전용입니다. staging/prod는 별도 시크릿 관리 절차를 따르세요.

```bash
# 필수 환경변수 설정
export BAO_ADDR="https://vault.example.com"
export BAO_TOKEN="<root token>"

export ITOP_DB_PASSWORD="<iTop DB 비밀번호>"
export UMAMI_DB_PASSWORD="<Umami DB 비밀번호>"
export LANGRAPH_DB_PASSWORD="<LangGraph DB 비밀번호>"
export OPENAI_API_KEY="<OpenAI API Key>"
export ITOP_ADMIN_PASSWORD="<iTop 관리자 비밀번호>"

# 실행
bash scripts/seed-secrets.sh
```

**입력되는 시크릿 경로**:
- `secret/dev/db/itop` — iTop DB 자격 증명
- `secret/dev/db/umami` — Umami DB 자격 증명
- `secret/dev/db/langraph` — LangGraph DB 자격 증명
- `secret/dev/app/langraph` — LangGraph 앱 시크릿 (API 키)
- `secret/dev/app/umami` — Umami 앱 시크릿
- `secret/dev/app/itop` — iTop 관리자 시크릿

---

### `bootstrap-helm-charts.sh` — Helm 차트 OCI 미러링

외부 Helm 차트를 SCP Container Registry(OCI)에 업로드하고 Argo CD에 등록합니다.

**SCP 정책 준수**: 외부 Helm 차트는 직접 사용 불가. SCR OCI를 통해서만 배포 가능.

```bash
# 필수 환경변수
export OCI_HELM_PUBLIC_ENDPOINT="k8smirror-<id>service.example-cloud.com"
export OCI_HELM_PRIVATE_ENDPOINT="k8smirror-<id>service.example-cloud.com"
export SCR_ACCESS_KEY_ID="<SCP IAM Access Key ID>"
export SCR_SECRET_ACCESS_KEY="<SCP IAM Secret Access Key>"
export SQUID_PROXY="http://<squid-vm-ip>:43128"

# 전체 실행 (차트 업로드 + Argo CD 등록)
bash scripts/bootstrap-helm-charts.sh

# 차트 업로드만
PUSH_ONLY=true bash scripts/bootstrap-helm-charts.sh

# Argo CD 등록만 (이미 업로드된 경우)
REGISTER_ONLY=true bash scripts/bootstrap-helm-charts.sh
```

**미러링 대상 차트** (7개):

| 차트 | 버전 | 출처 |
|------|------|------|
| openbao | 0.9.0 | openbao.github.io |
| signoz | 0.110.1 | charts.signoz.io |
| k8s-infra | 0.13.2 | charts.signoz.io |
| opentelemetry-collector | 0.108.0 | open-telemetry |
| istio/base | 1.29.0 | istio-release |
| istiod | 1.29.0 | istio-release |
| istio/gateway | 1.29.0 | istio-release |

---

### `mirror-images.sh` — 컨테이너 이미지 미러링

퍼블릭 컨테이너 이미지를 SCP Container Registry로 미러링합니다.

**SCP 정책 준수**: 클러스터에서 사용하는 모든 이미지는 `registry.example.com` 또는 SCR에서만 pull 가능.

```bash
# 필수 환경변수
export SCP_SCR_USERNAME="<SCR 사용자명>"
export SCP_SCR_PASSWORD="<SCR 비밀번호>"

# 전체 미러링 (21개 이미지)
bash scripts/mirror-images.sh

# 목록 확인만 (실제 push 없음)
bash scripts/mirror-images.sh --dry-run

# 로그인 테스트만
bash scripts/mirror-images.sh --login-only
```

**미러링 대상 분류**:

| 분류 | 이미지 수 | 예시 |
|------|-----------|------|
| GitOps (ArgoCD, Rollouts) | 4 | argocd:v2.13.3 |
| 시크릿 관리 (OpenBao, ESO) | 5 | openbao:2.2.0 |
| 데이터베이스 (CNPG, ClickHouse, MariaDB) | 3 | cloudnative-pg:1.28.1 |
| 모니터링 (SigNoz, OTel) | 4 | signoz:v0.110.1 |
| 서비스 메쉬 (Istio) | 2 | istio/pilot:1.29.0 |
| 베이스 유틸리티 | 2 | busybox:1.36.1 |
| 앱 워크로드 | 2 | umami:2.13.2 |

**커스텀 빌드 필요 이미지** (자동 미러 불가):
- `langraph/agent:1.0.0-dev.1` — 직접 빌드 필요
- `sample/app:1.0.0` — 직접 빌드 필요

---

### `cnpg-init.sh` — CloudNativePG 상태 확인

CloudNativePG Operator 및 DB 클러스터 상태를 출력합니다.

```bash
bash scripts/cnpg-init.sh
```

**확인 항목**:
- `cnpg-system` 네임스페이스의 Operator 파드 상태
- 전체 CNPG 클러스터 목록
- itop / umami / langraph-agent 네임스페이스별 클러스터 및 파드 상태
- PVC 상태

---

### `health-check.sh` — 전체 스택 헬스 체크 (간이)

주요 컴포넌트의 상태를 빠르게 확인합니다.

```bash
# dev 환경
bash scripts/health-check.sh dev

# make를 통한 실행
ENV=dev /usr/bin/make health-check
```

**확인 항목**:
1. 비정상 파드 탐지 (Running/Succeeded 이외)
2. CNPG DB 클러스터 Phase 확인
3. Argo CD 앱 상태 (itop, umami, langraph, cnpg, signoz, openbao)
4. OpenBao Initialized/Sealed/HA 상태

---

## day2/ — Day-2 운영 스크립트

### `day2/cluster-health-check.sh` — 상세 헬스 체크

`health-check.sh`보다 상세한 점검으로, 개별 컴포넌트를 PASS/FAIL로 판별합니다.

```bash
/usr/bin/make health-check ENV=dev
# 또는
bash scripts/day2/cluster-health-check.sh
```

**PASS/FAIL 점검 항목**:
- 노드 Ready 상태
- ArgoCD / Vault / ESO / Istio / 모니터링 / cert-manager 파드 실행 여부
- StorageClass (`bs-sc`) 존재 여부
- OpenBao Unsealed 상태
- Kyverno ClusterPolicy Ready 상태
- ClusterSecretStore `vault-backend` Valid 상태

---

### `day2/backup-vault.sh` — OpenBao Raft 스냅샷 백업

OpenBao의 Raft 스냅샷을 생성하고 로컬에 저장합니다.

```bash
# 직접 실행
ENV=dev bash scripts/day2/backup-vault.sh

# make를 통한 실행
ENV=dev /usr/bin/make backup-vault
```

**동작**:
1. `openbao-0` 파드에서 `vault operator raft snapshot save` 실행
2. 스냅샷을 `/tmp/vault-backups/vault-snapshot-<ENV>-<TIMESTAMP>.snap`으로 복사
3. 7일 이상 된 로컬 백업 자동 삭제

**운영 권장사항**: 스냅샷을 SCP Object Storage에 자동 업로드하도록 확장하세요.
(`scripts/day2/backup-vault.sh` 파일 내 TODO 참조)

---

### `day2/rotate-secrets.sh` — 시크릿 수동 갱신

ExternalSecret을 강제로 갱신하여 OpenBao에서 최신 시크릿을 재동기화합니다.

```bash
ENV=dev bash scripts/day2/rotate-secrets.sh
# 또는
ENV=dev /usr/bin/make rotate-secrets
```

**동작**:
1. `dev-apps`, `staging-apps`, `prod-apps`, `argocd` 네임스페이스의 모든 ExternalSecret에 `force-sync` 어노테이션 추가
2. Argo CD GitLab 저장소 Secret(`argocd-repo-gitlab`) 존재 여부 확인

---

## 공통 라이브러리

### `lib/prerequisites.sh`

`check_prerequisites()` 함수를 제공합니다. `bootstrap.sh`가 source하여 사용합니다.

**검사 항목**: kubectl, helm, tofu (필수), argocd (선택)

### `lib/ske-kubeconfig.sh`

`setup_kubeconfig <ENV>` 함수를 제공합니다. SCP SKE API를 통해 kubeconfig를 설정합니다.

---

## 전체 초기 구축 순서

```
1. 인프라 프로비저닝
   tofu apply (environments/dev.tfvars)

2. 클러스터 기본 설정
   make bootstrap ENV=dev

3. 컨테이너 이미지 미러링
   bash scripts/mirror-images.sh

4. Helm 차트 OCI 미러링
   bash scripts/bootstrap-helm-charts.sh

5. Argo CD 설치
   GITLAB_TOKEN=<token> make argocd-install ENV=dev

6. OpenBao 초기화
   make vault-init ENV=dev

7. 초기 시크릿 입력 (dev 전용)
   bash scripts/seed-secrets.sh

8. CNPG 상태 확인
   bash scripts/cnpg-init.sh

9. 전체 헬스 체크
   make health-check ENV=dev
```

---

## 문제 해결

| 증상 | 원인 | 해결 |
|------|------|------|
| `kubectl: command not found` | kubectl 미설치 | `brew install kubectl` |
| `helm 3.7.x detected` | Helm 버전 낮음 | `brew upgrade helm` (3.8+ 필요) |
| `BAO_ADDR 환경변수 없음` | OpenBao 주소 미설정 | `export BAO_ADDR=https://vault.example.com` |
| `SCR push 실패` | SCR 로그인 안됨 | `export SCP_SCR_USERNAME/PASSWORD` 후 재실행 |
| `KUBECONFIG 오류` | kubeconfig 경로 오류 | `export KUBECONFIG=~/.kube/scp-<env>-config` |
| Vault Sealed 상태 | 재시작 후 자동 unseal 안됨 | `bash scripts/day2/cluster-health-check.sh` → unseal 수동 실행 |
