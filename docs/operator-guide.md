# SCP GitOps 인프라 운영자 가이드

> **대상 독자**: SCP GitOps 인프라를 운영하는 DevOps/SRE 엔지니어 (Day-0 구축 ~ Day-2 운영)
> **TL;DR**: Day-0(인프라 초기 구성) → Day-1(서비스 배포) → Day-2(운영 자동화) 순서로 참조하세요.

---

## 목차

1. [이 프로젝트가 만드는 것](#1-이-프로젝트가-만드는-것)
2. [전체 아키텍처 이해](#2-전체-아키텍처-이해)
3. [Phase별 구현 내용](#3-phase별-구현-내용)
4. [운영자가 해야 할 일 — 단계별 절차](#4-운영자가-해야-할-일--단계별-절차)
5. [일상 운영 (Day-2 Operations)](#5-일상-운영-day-2-operations)
6. [필수 지식 목록](#6-필수-지식-목록)
7. [자주 발생하는 문제와 해결 방법](#7-자주-발생하는-문제와-해결-방법)
8. [환경별 플레이스홀더 교체 체크리스트](#8-환경별-플레이스홀더-교체-체크리스트)
9. [런북 색인](#9-런북-색인)

---

## 1. 이 프로젝트가 만드는 것

> 아키텍처 상세 설명은 [ARCHITECTURE.md](ARCHITECTURE.md)를 참조하세요.

이 저장소는 **Samsung Cloud Platform(SCP)** 위에서 GitOps 방식으로 인프라와 애플리케이션을 관리하는 플랫폼입니다.

| 레이어 | 도구 | 역할 |
|--------|------|------|
| 인프라(IaC) | OpenTofu + samsungcloudplatformv2 v3.1.7 | VPC, SKE 클러스터, DB, Object Storage 프로비저닝 |
| GitOps 엔진 | Argo CD | Git 변경을 감지해 클러스터에 자동 동기화 |
| 시크릿 관리 | OpenBao(Vault 포크) + ESO | DB 비밀번호·API 키 등 안전 보관 및 K8s Secret 자동 생성 |
| 정책 | Kyverno + OPA/Conftest | 배포 시 보안 정책 실시간 검증 |
| 서비스 메시 | Istio Ambient Mesh | 서비스 간 mTLS 자동 적용 |
| 관측성 | SigNoz(Prometheus + OpenTelemetry) | 메트릭·로그·트레이스 통합 |

**허용 리전**: `kr-west1`, `kr-east1` (SCP v2 제공 리전)
**이미지 레지스트리**: `registry.example.com` 전용

---

## 2. 전체 아키텍처 이해

### 2.1 저장소 디렉토리 구조

```
scp-gitops-gemini/
├── modules/                    # Terraform 재사용 모듈 (인프라 레고 블록)
│   ├── ske-cluster/            # Samsung Kubernetes Engine 클러스터
│   ├── vpc/                    # VPC, 서브넷, 라우팅
│   ├── security/               # 보안 그룹 (방화벽)
│   ├── bastion/                # SSH 점프 서버
│   ├── squid-proxy/            # 아웃바운드 트래픽 제어
│   ├── database/               # 관리형 데이터베이스
│   └── object-storage/         # 파일 저장소 (Terraform state 보관)
│
├── environments/               # 환경별 인프라 설정
│   ├── dev.tfvars              # 개발 환경 변수
│   ├── staging.tfvars          # 스테이징 환경 변수
│   └── prod.tfvars             # 운영 환경 변수
│
├── cluster-services/           # K8s 클러스터 공통 서비스
│   ├── namespaces/             # 네임스페이스 + 리소스 할당량
│   ├── storage/                # StorageClass 설정
│   ├── coredns/                # 내부 DNS 커스터마이징
│   ├── argocd/                 # ArgoCD Helm 설치 설정
│   ├── openbao/                # Vault 정책 및 초기화
│   ├── secrets/                # External Secrets Operator
│   ├── service-mesh/           # Istio 보안 정책
│   ├── rbac/                   # 역할 기반 접근 제어
│   ├── network-policies/       # 네트워크 분리 정책
│   ├── cert-manager/           # TLS 인증서 자동화
│   └── argo-rollouts/          # Canary 배포 설정
│
├── gitops-control-plane/       # ArgoCD 설정 (GitOps의 두뇌)
│   ├── argocd/                 # ArgoCD ConfigMap, RBAC
│   ├── projects/               # ArgoCD 프로젝트 (권한 범위)
│   └── apps/                   # ArgoCD Application 정의
│       ├── app-of-apps.yaml    # 모든 앱의 최상위 진입점
│       ├── applicationset-services.yaml
│       ├── applicationset-apps.yaml
│       └── applicationset-infra.yaml
│
├── app-manifests/              # 배포할 애플리케이션 K8s 매니페스트
│   ├── base/                   # 공통 기본 설정
│   └── overlays/               # 환경별 오버라이드
│       ├── dev/
│       ├── staging/
│       └── prod/
│
├── policies/
│   ├── kyverno/                # K8s 런타임 보안 정책 (10개)
│   ├── opa/                    # CI 파이프라인 정책 (Terraform 검증)
│   └── conftest/               # Terraform plan 검증
│
├── scripts/
│   ├── bootstrap.sh            # 클러스터 초기화 오케스트레이터
│   ├── install-argocd.sh       # ArgoCD 설치
│   ├── init-vault.sh           # Vault 초기화
│   └── day2/                   # 일상 운영 스크립트
│
└── docs/
    └── runbooks/               # 장애 대응 런북
```

### 2.2 데이터 흐름

```
[개발자]
    │  git push
    ▼
[GitHub] ──→ [GitHub Actions CI]
                │  정책 검증
                │  - OPA: Terraform 규칙 검사
                │  - Kyverno: K8s 매니페스트 검사
                │  - Conftest: 인프라 정책 검사
                ▼
[ArgoCD] ──→ Git 변경 감지 (3분 주기 또는 webhook)
    │
    ├─→ [infra-project]     environments/ 변경 → tofu apply
    ├─→ [platform-project]  cluster-services/ 변경 → kubectl apply
    └─→ [apps-project]      app-manifests/ 변경 → kustomize apply
                ▼
[SCP SKE 클러스터]
    ├─→ Istio Ambient Mesh: 서비스 간 mTLS 자동 적용
    ├─→ Kyverno: 배포 시 보안 정책 실시간 검증
    ├─→ Vault/ESO: 시크릿 자동 주입
    └─→ cert-manager: TLS 인증서 자동 발급
```

### 2.3 환경 구조

| 환경 | 동기화 방식 | 특징 |
|------|------------|------|
| **dev** | 자동 (push 즉시) | 이미지 자동 업데이트, 관대한 보안 정책 |
| **staging** | 자동 (semver 범위) | 운영과 동일한 보안 정책, 카나리 배포 |
| **prod** | **수동 승인 필수** | 모든 변경에 사람이 직접 sync 클릭 |

---

## 3. Phase별 구현 내용

### Phase 1: Kubernetes 컨트롤-플레인 초기화

**목적:** 클러스터가 생성된 후 워크로드를 안전하게 배포할 수 있는 기반 환경 구성

#### 무엇을 만들었나?

**네임스페이스 계층 구조** (`cluster-services/namespaces/`)

쿠버네티스에서 네임스페이스는 "방"과 같습니다. 각 방마다 규칙(ResourceQuota)과 기본값(LimitRange)을 설정합니다.

```
시스템 방:
├── argocd          # GitOps 엔진이 사는 방
├── istio-system    # 서비스 메시 컨트롤러
├── monitoring      # 모니터링 도구
├── logging         # 로그 수집
├── vault           # 시크릿 관리자
├── external-secrets # 시크릿 동기화 에이전트
└── cert-manager    # 인증서 발급기

워크로드 방:
├── dev-apps        # 개발 환경 앱
├── staging-apps    # 스테이징 환경 앱
└── prod-apps       # 운영 환경 앱
```

**ResourceQuota 예시 (prod-apps):**
```yaml
# prod 환경은 더 많은 자원 허용
requests.cpu: "16"      # 최소 CPU 요청 합계
limits.cpu: "32"        # 최대 CPU 제한 합계
requests.memory: 32Gi
limits.memory: 64Gi
pods: "100"             # 최대 Pod 수
```

**StorageClass** (`cluster-services/storage/`)

SCP SKE는 두 종류의 스토리지를 제공합니다:

| StorageClass | 타입 | 볼륨 확장 | 언제 사용 |
|-------------|------|----------|---------|
| `nfs-subdir-external-sc` | NFS (기본값) | 불가 | 간단한 파일 공유 |
| `bs-sc` (**우리가 기본으로 설정**) | Block Storage | **가능** | DB, 고성능 워크로드 |
| `nfs-subdir-external-sc-retain` | NFS | 불가 | 데이터 보존 필요 시 |
| `bs-sc-retain` | Block Storage | **가능** | DB + 데이터 보존 |

> **왜 bs-sc를 기본값으로?** NFS는 볼륨 확장이 안 되어 나중에 디스크 부족 시 대응이 어렵습니다.

실제 provisioner 이름:
- Block Storage: `blockstorage.csi.samsungcloud.com`
- NFS: `cluster.local/nfs-subdir-external-provisioner`

**CoreDNS 커스터마이징** (`cluster-services/coredns/`)

클러스터 내부에서 `registry.example.com` 같은 내부 도메인을 해석할 수 있게 합니다.

```
클러스터 내 Pod가 registry.example.com 요청
    → CoreDNS가 내부 DNS(실제 SCP DNS IP)에 질의
    → 실제 Harbor 서버 IP 반환
    → Pod가 이미지를 다운로드
```

> CoreDNS 플레이스홀더(`__SCP_DNS_SERVER_1__`, `__HARBOR_INTERNAL_IP__`, `__GITLAB_INTERNAL_IP__`)는 클러스터 접근 후 kustomize 오버레이에서 실제 IP로 교체 필요합니다. [8절 체크리스트](#8-환경별-플레이스홀더-교체-체크리스트) 참조.

**Istio Ambient Mesh 설정**

기존 Istio(사이드카 방식) vs Ambient Mesh:

```
[기존 사이드카 방식]
Pod = 앱 컨테이너 + envoy 사이드카 컨테이너
→ Pod마다 추가 메모리/CPU 소비
→ 사이드카 주입 설정 복잡

[Ambient Mesh 방식] ← 우리가 선택
ztunnel이 노드 레벨에서 모든 트래픽 처리
→ Pod는 순수하게 앱만 실행
→ 네임스페이스에 레이블 하나만 추가하면 됨
```

```yaml
# 이 레이블 하나로 해당 네임스페이스의 모든 Pod가 Ambient Mesh에 참여
labels:
  istio.io/dataplane-mode: ambient
```

---

### Phase 2: 보안 기반 구축

**목적:** 시크릿 관리, 인증/인가, 접근 제어 완성

#### ArgoCD 설치 (`cluster-services/argocd/`, `scripts/install-argocd.sh`)

ArgoCD는 "Git을 바라보는 자동 배포 로봇"입니다.

```
ArgoCD 동작 원리:
1. GitLab 저장소를 지속적으로 감시
2. 클러스터 현재 상태와 Git 상태 비교
3. 차이가 있으면 클러스터를 Git 상태로 동기화
```

ArgoCD 설치 시 주의사항:
- 모든 이미지는 `registry.example.com`에서만 가져와야 함
  - ArgoCD: `registry.example.com/argoproj/argocd:v2.13.3`
  - Redis: `registry.example.com/redis/redis:7.2.4-alpine`
- GitLab 접근 토큰은 환경변수(`GITLAB_TOKEN`)로 주입
- prod 환경은 HA(고가용성) 모드로 설치 (2개 이상 복제본, `cluster-services/argocd/helm-values-prod.yaml` 사용)

#### OpenBao/Vault 초기화 (`scripts/init-vault.sh`)

Vault는 "시크릿 금고"입니다. DB 비밀번호, API 키 등을 안전하게 보관합니다.

```
초기화 과정:
1. vault operator init → unseal key 5개 + root token 생성
2. vault operator unseal (3번) → 금고 개방
3. K8s auth method 활성화 → K8s ServiceAccount로 인증 가능
4. 정책 설정 → 역할별 접근 범위 제한
```

**Auto Unseal (권장):** `cluster-services/openbao/helm-values.yaml`에 SCP KMS 자동 언실이 이미 구성되어 있습니다.

```hcl
seal "awskms" {
  region     = "kr-west1"
  kms_key_id = "scp-openbao-unseal-key"
  endpoint   = "https://kms.service.example.internal"
}
```

SCP KMS 연동이 완료되면 Pod 재시작 시 자동으로 Unseal됩니다. 그 전까지는 수동 unseal이 필요합니다. ([런북 참조](#9-런북-색인))

**정책 매트릭스:**

| 정책 이름 | 접근 경로 | 대상 |
|----------|---------|------|
| `platform` | `scp/*` 전체 | 플랫폼 팀 |
| `app-dev` | `scp/data/apps/dev/*` 읽기 | dev 앱 |
| `app-staging` | `scp/data/apps/staging/*` 읽기 | staging 앱 |
| `app-prod` | `scp/data/apps/prod/*` 읽기 | prod 앱 |
| `external-secrets` | `scp/data/*` 전체 읽기 | ESO |

> **중요:** `vault-init-<env>.json` 파일에 unseal key와 root token이 저장됩니다. 즉시 안전한 곳에 백업하고 삭제하세요!

#### External Secrets Operator (ESO)

ESO는 "Vault와 K8s 사이의 번역가"입니다.

```
흐름:
Vault (scp/data/apps/dev/database)
    → ESO가 주기적으로 읽어옴 (refreshInterval: 1h)
    → K8s Secret (db-credentials) 으로 자동 생성/갱신
    → Pod가 K8s Secret을 환경변수로 사용
```

Slack token, Harbor robot account token 등 PLACEHOLDER 값은 ESO를 통해 Vault에서 자동 주입됩니다:
- `gitops-control-plane/argocd/argocd-notifications-secret.yaml` → `scp/platform/slack-token`
- `cluster-services/argocd-image-updater/registries.yaml` → `scp/platform/harbor-robot-token`

#### RBAC 매트릭스 (`cluster-services/rbac/`)

| 역할 | dev-apps | staging-apps | prod-apps | 비고 |
|------|---------|-------------|---------|------|
| `platform-admin` | 전체 | 전체 | 전체 | cluster-admin |
| `infra-team` | 전체 | 전체 | 읽기+exec | |
| `dev-team` | **전체** | 읽기+로그 | 없음 | |
| `staging-team` | 읽기 | **전체** | 읽기+로그 | |
| `prod-ops` | 읽기 | 읽기 | **전체** | |

> RBAC 바인딩 파일(`*-binding.yaml`)의 subject 그룹명은 실제 SCP IAM 그룹으로 교체 필요합니다. [8절 체크리스트](#8-환경별-플레이스홀더-교체-체크리스트) 참조.

---

### Phase 3: 정책 및 네트워크 강화

**목적:** 잘못된 배포를 사전에 차단하고 네임스페이스 간 트래픽을 제어

#### Kyverno 정책 10개 (`policies/kyverno/`)

Kyverno는 "K8s 입구 보안요원"입니다. Pod 생성 요청이 들어오면 정책을 검사하고 통과/차단합니다.

| 정책 | 효과 | 예시 |
|------|------|------|
| `restrict-registries` | **차단** (audit) | `nginx:latest` → 불가, `registry.example.com/nginx:1.25` → 가능 |
| `disallow-latest-tag` | **차단** | `:latest` 태그 사용 불가 |
| `require-labels` | **차단** | `team`, `environment` 레이블 없으면 거부 |
| `resource-limits` | **차단** | CPU/메모리 제한 없는 컨테이너 거부 |
| `require-run-as-nonroot` | **차단** (staging/prod) | root 실행 컨테이너 거부 |
| `restrict-host-ports` | **차단** | `hostPort` 사용 불가 |
| `restrict-volume-types` | **차단** | `hostPath` 볼륨 불가 |
| `disallow-default-namespace` | **차단** | `default` NS 배포 불가 |
| `require-probes` | 감사 (staging/prod) | readiness/liveness probe 없으면 경고 |
| `require-network-policy` | 감사 | NetworkPolicy 없는 NS 경고 |

**Enforce vs Audit 차이:**
- `Enforce`: 위반 시 배포 즉시 **거부** (오류 반환)
- `Audit`: 위반 시 **경고만** 기록 (배포는 허용)

#### NetworkPolicy 계층 구조

```
기본값: 모든 트래픽 차단 (default-deny-all)
         ↓
예외 허용 (명시적으로 열어주는 것만 통과):
  ✅ DNS (포트 53) → CoreDNS 질의
  ✅ Prometheus (포트 9090, 8080) → 모니터링 수집
  ✅ Istio HBONE (포트 15008) → Ambient Mesh 터널
  ✅ ArgoCD → 앱 배포
  ✅ Vault (포트 8200) → 시크릿 조회
  ✅ 같은 네임스페이스 내 Pod 간 통신
  ✅ CNPG PostgreSQL (포트 5432) → DB 접근
```

#### cert-manager TLS 인증서 자동화

```
cert-manager 동작:
1. Self-signed Issuer로 SCP 내부 CA 생성
2. CA로 서비스별 인증서 발급
   - ArgoCD: argocd.example.com (90일)
   - Vault:  vault.example.com (90일)
3. 만료 15일 전 자동 갱신
4. 갱신된 인증서가 Secret에 자동 업데이트
5. Pod가 Secret을 마운트하여 사용
```

> `cluster-services/cert-manager/certificates/argocd-tls.yaml`의 DNS 이름(`argocd.example.com`)은 실제 ArgoCD 접근 주소로 교체하세요.

---

### Phase 4: 운영 파이프라인 및 Day-2 자동화

**목적:** 안정적인 배포 전략, 알림, 일상 운영 자동화

#### syncWave 부트스트랩 순서

ArgoCD로 처음 클러스터를 구성할 때 설치 순서가 중요합니다:

```
Wave -10: app-of-apps        # 가장 먼저 — 모든 앱의 부모
Wave -5:  namespaces/storage/coredns  # 기반 리소스
Wave -3:  cert-manager       # TLS 인증서 발급기 먼저
Wave -2:  vault, ESO         # 시크릿 관리자 준비
Wave -1:  istio-system       # 서비스 메시 준비
Wave  0:  argocd, rbac       # 제어 평면
Wave  1:  monitoring, logging # 관측성 도구
Wave  2:  network-policies   # 네트워크 정책 적용
Wave  5:  kyverno policies   # 보안 정책 (마지막에 적용해야 기존 리소스 차단 안 함)
Wave 10:  apps               # 비즈니스 앱 배포
```

> **왜 순서가 중요한가?** cert-manager 없이 Vault TLS 인증서를 먼저 만들려 하면 실패합니다. Vault 없이 ESO를 시작하면 시크릿을 못 가져옵니다.

#### Canary 배포 전략 (Argo Rollouts)

```
[dev 환경]
새 버전 → 즉시 100% 교체 (Rolling Update)

[staging 환경]
새 버전 → 20% 트래픽 → 5분 대기 → 50% → 5분 → 100%
만약 에러율 > 5% → 자동 롤백

[prod 환경]
새 버전 → 10% 트래픽 → 수동 승인 대기
→ 승인 → 50% → 수동 승인 대기 → 100%
→ 거부 → 즉시 롤백
```

Canary 분석은 Prometheus 메트릭을 사용합니다:
- 엔드포인트: `http://prometheus-operated.monitoring.svc.cluster.local:9090`
- 성공 조건: HTTP 5xx 제외 성공률 95% 이상, 5분 주기 측정, 3회 연속 실패 시 롤백

#### ArgoCD Notifications (Slack 알림)

Slack 토큰은 ESO를 통해 Vault `scp/platform/slack-token`에서 자동 주입됩니다.

| 채널 | 트리거 | 알림 내용 |
|------|--------|---------|
| `#platform-alerts` | sync 실패 | 어떤 앱이 왜 실패했는지 |
| `#platform-alerts` | 상태 저하 | 앱이 비정상 상태 |
| `#platform-alerts` | 30분+ Out-of-Sync | Git과 클러스터 상태 불일치 |
| `#platform-deploy` | sync 성공 (staging/prod) | 배포 완료 알림 |
| `#platform-deploy` | prod 배포 시작 | 프로덕션 배포 알림 |

---

## 4. 운영자가 해야 할 일 — 단계별 절차

### 4.1 사전 준비 (Day-0 전)

SCP 콘솔 또는 SCP 지원팀을 통해 아래 항목을 미리 확보하세요:

```
필수 확보 항목:
  □ SCP 계정 Access Key / Secret Key (IaC용)
  □ SCP SKE 클러스터 생성 완료 확인
  □ Harbor 내부 레지스트리 접근 권한
  □ GitLab 저장소 및 Personal Access Token (GITLAB_TOKEN)
  □ Slack Bot Token (Notifications용) → Vault에 저장 예정
  □ Harbor Robot Account Token → Vault에 저장 예정

SCP 콘솔에서 미리 확인:
  □ SKE 클러스터 kubeconfig 다운로드
  □ Harbor 서버 IP 주소
  □ GitLab 서버 IP 주소
  □ SCP 내부 DNS 서버 IP (보통 VPC DNS)
```

### 4.2 최초 클러스터 부트스트랩 (Day-0)

> **전제 조건:** SCP에서 VPC, SKE 클러스터가 이미 생성되어 있어야 합니다.

```bash
# Step 1: 저장소 클론
git clone https://git.example.com/platform/scp-gitops-gemini.git
cd scp-gitops-gemini

# Step 2: SCP 자격증명 설정
# ~/.scpconf/credentials.json 또는 환경변수 설정
export SCP_TF_ACCESS_KEY="your-access-key"
export SCP_TF_SECRET_KEY="your-secret-key"

# Step 3: kubeconfig 설정
# 방법 1: SCP 콘솔 → Kubernetes Engine → 클러스터 선택 → kubeconfig 다운로드
# 방법 2: SCP CLI 사용
#   scp ske get-kubeconfig --cluster-name <name> --region kr-west1
cp <다운로드한-kubeconfig> ~/.kube/scp-dev
export KUBECONFIG=~/.kube/scp-dev

# Step 4: 연결 확인
kubectl cluster-info
kubectl get nodes

# Step 5: Phase 1 부트스트랩 (네임스페이스/StorageClass/CoreDNS)
# ⚠️ 먼저 8절 체크리스트에서 IP 플레이스홀더를 실제 값으로 교체하세요
/usr/bin/make bootstrap ENV=dev

# Step 6: ArgoCD 설치
export GITLAB_TOKEN=<your-gitlab-token>
/usr/bin/make argocd-install ENV=dev

# Step 7: ArgoCD 초기 비밀번호 확인
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d
echo  # 줄바꿈

# Step 8: ArgoCD UI 접근 확인
kubectl port-forward svc/argocd-server -n argocd 8080:443
# 브라우저: https://localhost:8080 (admin / Step 7 비밀번호)

# Step 9: Vault 초기화
/usr/bin/make vault-init ENV=dev
# ⚠️ /tmp/vault-init-dev.json 파일을 즉시 안전한 곳에 백업!
# 백업 후 삭제: rm /tmp/vault-init-dev.json

# Step 10: Vault에 초기 시크릿 저장
# Slack 토큰
kubectl exec -n vault openbao-0 -- \
  vault kv put scp/platform/slack-token \
  token="xoxb-your-slack-bot-token"

# Harbor robot account 토큰
kubectl exec -n vault openbao-0 -- \
  vault kv put scp/platform/harbor-robot-token \
  token="your-harbor-robot-token"

# Step 11: App-of-Apps 동기화
kubectl apply -f gitops-control-plane/apps/app-of-apps.yaml
argocd app sync app-of-apps

# Step 12: 전체 헬스체크
/usr/bin/make health-check ENV=dev
```

### 4.3 환경별 IP/값 교체 (Day-0 필수)

클러스터 접근 후 반드시 확인하고 교체해야 할 값들입니다. [8절 체크리스트](#8-환경별-플레이스홀더-교체-체크리스트)를 참조하세요.

```bash
# 1. StorageClass의 실제 provisioner 이름 확인
kubectl get sc -o wide
kubectl get sc bs-sc -o yaml | grep provisioner
# 예상 결과: blockstorage.csi.samsungcloud.com

kubectl get sc nfs-subdir-external-sc -o yaml | grep provisioner
# 예상 결과: cluster.local/nfs-subdir-external-provisioner

# 2. CSI 드라이버 이름 확인
kubectl get csidriver
# VolumeSnapshotClass driver와 일치시킬 것

# 3. CoreDNS custom include 방식 확인
kubectl get cm -n kube-system | grep coredns
kubectl describe cm coredns -n kube-system
# "import /etc/coredns/custom/*.override" 줄이 있어야 함
# 없으면 cluster-services/coredns/coredns-custom-cm.yaml 방식 재검토 필요

# 4. 실제 IP 확인 후 kustomize 오버레이에서 플레이스홀더 교체
# - __SCP_DNS_SERVER_1__, __SCP_DNS_SERVER_2__ → SCP 내부 DNS IP
# - __HARBOR_INTERNAL_IP__ → 실제 Harbor IP
# - __GITLAB_INTERNAL_IP__ → 실제 GitLab IP

# 5. RBAC 바인딩 그룹명 확인
kubectl get clusterrolebinding | grep scp
# platform-admin-binding, dev-team-binding 등의 subject를 실제 팀 그룹으로 교체
```

### 4.4 새 애플리케이션 배포 (Day-1)

```bash
# 1. app-manifests/base/에 매니페스트 작성
# 필수 레이블 포함 (Kyverno 정책):
#   team: <팀이름>
#   environment: <dev|staging|prod>

# 2. app-manifests/overlays/<env>/에 환경별 오버라이드 작성
# 이미지 태그 예시:
#   registry.example.com/myteam/myapp:1.0.0

# 3. Git에 push → ArgoCD가 자동 감지하여 배포

# 배포 상태 확인
kubectl get pods -n dev-apps
kubectl get rollout -n dev-apps  # Argo Rollouts 사용 시
argocd app get <app-name>
```

### 4.5 시크릿 추가

```bash
# Vault에 시크릿 추가
kubectl exec -n vault openbao-0 -- \
  vault kv put scp/apps/dev/my-service \
  api_key="값" \
  db_password="값"

# ExternalSecret 리소스 생성 (cluster-services/secrets/external-secret-templates/ 참고)
# → ESO가 자동으로 K8s Secret 생성

# 강제 갱신 (즉시 적용 필요 시)
kubectl annotate externalsecret <name> -n <namespace> \
  force-sync=$(date +%s) --overwrite
```

### 4.6 prod 배포 승인 (Day-1)

```bash
# ArgoCD UI에서:
# 1. Applications → 해당 앱 선택
# 2. SYNC 버튼 클릭
# 3. 확인 대화상자에서 SYNCHRONIZE 클릭

# 또는 CLI:
argocd app sync <app-name> --namespace argocd

# Argo Rollouts prod Canary 승인:
kubectl argo rollouts promote <rollout-name> -n prod-apps

# Canary 롤백 (문제 발생 시):
kubectl argo rollouts abort <rollout-name> -n prod-apps
```

---

## 5. 일상 운영 (Day-2 Operations)

### 5.1 매일 확인사항

```bash
# 전체 헬스체크
/usr/bin/make health-check ENV=prod

# 비정상 Pod 확인
kubectl get pods -A --field-selector=status.phase!=Running,status.phase!=Succeeded

# 인증서 만료 확인 (30일 이내)
kubectl get certificate -A
kubectl get certificate -A -o json | \
  jq '.items[] | {name: .metadata.name, ns: .metadata.namespace, expiry: .status.notAfter}'

# ArgoCD Out-of-Sync 앱 확인
argocd app list | grep -E "OutOfSync|Degraded"

# Vault 상태 확인
kubectl exec -n vault openbao-0 -- vault status
```

### 5.2 주간 작업

```bash
# Vault 백업
/usr/bin/make backup-vault ENV=prod
# 백업 파일은 SCP Object Storage에 업로드 권장:
# scp-ob put vault-backup-$(date +%Y%m%d).tar.gz \
#   s3://scp-gitops-backups-prod/vault/

# Secret rotation (필요 시)
/usr/bin/make rotate-secrets ENV=prod

# 미사용 이미지 정리 (harbor 콘솔에서)
# Harbor → 프로젝트 → Garbage Collection

# 드리프트 감지 확인 (GitHub Actions 결과)
# GitHub → Actions → Terraform Drift Detection 워크플로우 확인
```

### 5.3 월간 작업

```bash
# CA 인증서 유효기간 확인 (연간 교체)
kubectl get certificate scp-ca -n cert-manager -o json | \
  jq '.status.notAfter'

# Kyverno 정책 감사 리포트 확인
kubectl get policyreport -A
kubectl get clusterpolicyreport

# RBAC 권한 감사
kubectl auth can-i --list --as=system:serviceaccount:dev-apps:default

# OpenTofu 상태 파일 무결성 확인
cd environments && tofu show -json | jq '.values.root_module.resources | length'
```

### 5.4 주요 Makefile 명령어

> **주의:** zsh 환경에서는 반드시 `/usr/bin/make` 를 사용하세요 (make autoload 충돌 방지).

```bash
# 인프라 관련
/usr/bin/make validate ENV=dev        # Terraform 유효성 검사
/usr/bin/make plan ENV=dev            # 변경 사항 미리보기
/usr/bin/make apply ENV=dev           # 인프라 적용

# 클러스터 운영
/usr/bin/make bootstrap ENV=dev       # 클러스터 초기화
/usr/bin/make argocd-install ENV=dev  # ArgoCD 설치
/usr/bin/make vault-init ENV=dev      # Vault 초기화
/usr/bin/make health-check ENV=dev    # 헬스체크

# 정책 관리
/usr/bin/make kyverno-apply           # Kyverno 정책 적용
/usr/bin/make netpol-apply ENV=dev    # NetworkPolicy 적용
/usr/bin/make cert-manager-apply      # cert-manager 인증서 적용

# Day-2
/usr/bin/make backup-vault ENV=dev    # Vault 백업
/usr/bin/make rotate-secrets ENV=dev  # Secret rotation

# 검증
/usr/bin/make security-scan           # 보안 스캔
/usr/bin/make policy-test             # 정책 테스트

# 직접 tofu 명령 (권장)
cd environments && \
  AWS_ACCESS_KEY_ID="$SCP_TF_ACCESS_KEY" \
  AWS_SECRET_ACCESS_KEY="$SCP_TF_SECRET_KEY" \
  tofu plan -var-file=dev.tfvars
```

---

## 6. 필수 지식 목록

### 6.1 기본 필수 (반드시 알아야 함)

#### Kubernetes 핵심 개념

| 개념 | 설명 | 학습 자료 |
|------|------|---------|
| **Pod** | K8s에서 배포의 최소 단위 (컨테이너 묶음) | kubernetes.io/docs |
| **Deployment** | Pod를 관리하는 상위 리소스 (롤링 업데이트) | |
| **Service** | Pod에 안정적인 네트워크 접점 제공 | |
| **Namespace** | 클러스터 내 논리적 격리 공간 | |
| **ConfigMap/Secret** | 설정값/민감정보 저장 | |
| **PVC/PV** | 영구 스토리지 요청/제공 | |
| **RBAC** | 역할 기반 접근 제어 | |
| **ResourceQuota** | 네임스페이스 자원 제한 | |
| **NetworkPolicy** | 네트워크 접근 제어 규칙 | |

#### Kustomize

```bash
# Kustomize = YAML을 환경별로 커스터마이징하는 도구
# base/에 공통 설정, overlays/<env>/에 차이점만 정의

# 예시: dev 환경에 이미지 태그 오버라이드
# overlays/dev/kustomization.yaml:
images:
  - name: registry.example.com/sample/app
    newTag: "1.0.0-dev.1"  # base의 1.0.0 대신 이 태그 사용
```

#### Helm

```bash
# Helm = K8s 앱 패키지 매니저 (apt/brew와 유사)
helm install <이름> <차트> --values <values.yaml>
helm upgrade <이름> <차트> --values <values.yaml>
helm list -n <namespace>
```

### 6.2 GitOps 및 ArgoCD

| 개념 | 설명 |
|------|------|
| **GitOps** | Git을 Single Source of Truth로 사용하는 운영 방식 |
| **App-of-Apps** | ArgoCD Application들을 관리하는 최상위 Application |
| **ApplicationSet** | 여러 환경에 동일한 앱을 패턴으로 배포 |
| **syncWave** | 설치 순서 제어 (숫자가 낮을수록 먼저) |
| **selfHeal** | 클러스터 상태가 Git과 달라지면 자동 복원 |
| **prune** | Git에서 삭제된 리소스를 클러스터에서도 삭제 |

### 6.3 보안 관련

| 개념 | 설명 |
|------|------|
| **mTLS** | 양방향 TLS — 클라이언트와 서버 모두 인증서로 인증 |
| **Ambient Mesh** | 사이드카 없이 노드 레벨에서 mTLS 처리 |
| **RBAC** | Role + RoleBinding으로 "누가 무엇을 할 수 있나" 정의 |
| **PSA** | Pod Security Admission — Pod 보안 수준 강제 |
| **NetworkPolicy** | IP/포트 기반 Pod 간 트래픽 제어 |
| **OPA** | Terraform 코드를 CI에서 정책 검사 |
| **Kyverno** | K8s 리소스를 런타임에 정책 검사 |

### 6.4 Vault/시크릿 관리

```bash
# Vault 기본 명령어 (kubectl exec 경유)
kubectl exec -n vault openbao-0 -- vault status
kubectl exec -n vault openbao-0 -- vault kv put scp/apps/dev/db pw=1234
kubectl exec -n vault openbao-0 -- vault kv get scp/apps/dev/db
kubectl exec -n vault openbao-0 -- vault kv delete scp/apps/dev/db
kubectl exec -n vault openbao-0 -- vault policy list
kubectl exec -n vault openbao-0 -- vault auth list

# 감사 로그 활성화 (초기화 후 1회 실행)
kubectl exec -n vault openbao-0 -- \
  vault audit enable file file_path=/bao/audit/audit.log
```

### 6.5 IaC (OpenTofu/Terraform)

```bash
# 기본 워크플로우
tofu init        # 프로바이더 다운로드
tofu plan        # 변경 사항 미리보기 (실제 적용 안 함)
tofu apply       # 실제 인프라 적용
tofu destroy     # 인프라 삭제 (주의!)
tofu output      # 출력값 확인

# SCP 특이사항
# - 프로바이더: samsungcloudplatformv2 v3.1.7
# - 자격증명: ~/.scpconf/credentials.json 또는 환경변수
# - 허용 리전: kr-west1, kr-east1만
# - 방화벽 룰 병렬 생성 시 레이스 컨디션 가능 → -parallelism=1 권장
# - IGW 방화벽 exsmall 크기는 최대 5룰 → 초과 시 SCP 콘솔에서 small로 업그레이드

# SCP Provider 제약사항 (주요)
# - 서버 타입: s1v{cpu}m{mem} 형식 (예: s1v4m8) — s1.large 형식 사용 불가
# - 서브넷 타입: GENERAL만 지원
# - VPC당 GENERAL 서브넷 최대 3개 (dev 쿼터)
```

### 6.6 학습 로드맵

```
초급 (1~2주):
  ✓ Docker 기본
  ✓ kubectl 기본 명령어
  ✓ K8s 핵심 리소스 (Pod, Deployment, Service, Namespace)
  ✓ YAML 문법

중급 (2~4주):
  ✓ Kustomize
  ✓ Helm
  ✓ GitOps 개념
  ✓ ArgoCD 기본 사용
  ✓ Terraform/OpenTofu 기본

고급 (1~2달):
  ✓ RBAC 설계
  ✓ NetworkPolicy
  ✓ Istio/Ambient Mesh
  ✓ Vault 운영
  ✓ 보안 정책 (OPA, Kyverno)
  ✓ 배포 전략 (Canary, Blue-Green)
  ✓ 모니터링 (Prometheus, Grafana, SigNoz)
```

---

## 7. 자주 발생하는 문제와 해결 방법

### 7.1 Pod가 시작되지 않는 경우

```bash
# 상태 확인
kubectl describe pod <pod-name> -n <namespace>
kubectl logs <pod-name> -n <namespace>
kubectl logs <pod-name> -n <namespace> --previous  # 이전 실행 로그

# 흔한 원인:
# 1. 이미지를 harbor에서 못 가져옴
kubectl get events -n <namespace> | grep "Failed to pull"
#    → harbor 접근 가능 여부 확인
#    → harbor robot account 토큰 만료 여부 확인
#    → coredns-custom-cm.yaml의 harbor IP가 정확한지 확인

# 2. Kyverno 정책에 의해 차단됨
kubectl get events -n <namespace> | grep "admission webhook"
#    → 정책 위반 내용 확인 (레이블 누락, latest 태그, root 실행 등)
kubectl get policyreport -n <namespace>

# 3. 리소스 부족 (CPU/메모리 쿼터 초과)
kubectl describe ns <namespace> | grep -A10 "Resource Quotas"

# 4. Vault/ESO 시크릿 주입 실패
kubectl describe externalsecret <name> -n <namespace>
#    → Vault 연결 상태 확인
#    → ESO ClusterSecretStore 상태 확인
kubectl get clustersecretstore -A
```

### 7.2 ArgoCD가 동기화 안 되는 경우

```bash
# ArgoCD 앱 상태 확인
argocd app get <app-name>
argocd app diff <app-name>  # Git vs 클러스터 차이 확인

# GitLab 저장소 연결 확인
argocd repo list

# 저장소 연결 오류 시 Secret 재생성
kubectl -n argocd create secret generic argocd-repo-gitlab \
  --from-literal=type=git \
  --from-literal=url="https://git.example.com/platform/scp-gitops-gemini.git" \
  --from-literal=username="${GITLAB_USER}" \
  --from-literal=password="${GITLAB_TOKEN}" \
  --dry-run=client -o yaml | kubectl apply -f -

# 수동 동기화 강제 실행
argocd app sync <app-name> --force

# App-of-Apps 전체 재동기화
argocd app sync app-of-apps --cascade
```

### 7.3 Vault가 Sealed 상태인 경우

```bash
kubectl exec -n vault openbao-0 -- vault status
# Sealed: true → 아래 절차 실행

# 수동 unseal (SCP KMS 미연동 시)
# unseal key는 초기화 시 백업한 vault-init-<env>.json에서 확인
kubectl exec -n vault openbao-0 -- vault operator unseal <key-1>
kubectl exec -n vault openbao-0 -- vault operator unseal <key-2>
kubectl exec -n vault openbao-0 -- vault operator unseal <key-3>

# 상세 절차: docs/runbooks/vault-unseal.md 참조
```

### 7.4 인증서 오류

```bash
# 인증서 상태 확인
kubectl get certificate -A
kubectl describe certificate <name> -n <namespace>

# CertificateRequest 확인
kubectl get certificaterequest -A

# 수동 갱신 강제 실행
kubectl delete certificaterequest -n <namespace> <cert-name>
# 또는
kubectl annotate certificate <cert-name> -n <namespace> \
  cert-manager.io/issuer-name=scp-ca-issuer --overwrite

# 상세 절차: docs/runbooks/certificate-rotation.md 참조
```

### 7.5 StorageClass / PVC 문제

```bash
# PVC 상태 확인
kubectl get pvc -A
kubectl describe pvc <pvc-name> -n <namespace>

# StorageClass 확인
kubectl get sc -o wide
# bs-sc가 (default)로 표시되어야 함

# VolumeSnapshot 지원 확인
kubectl get volumesnapshotclass
# driver가 blockstorage.csi.samsungcloud.com 인지 확인

# PVC 볼륨 확장 (bs-sc 계열만 지원)
kubectl patch pvc <pvc-name> -n <namespace> \
  -p '{"spec":{"resources":{"requests":{"storage":"50Gi"}}}}'
```

### 7.6 Argo Rollouts Canary 분석 실패

```bash
# Rollout 상태 확인
kubectl argo rollouts get rollout <name> -n <namespace>
kubectl argo rollouts status <name> -n <namespace>

# AnalysisRun 상세 확인
kubectl get analysisrun -n <namespace>
kubectl describe analysisrun <name> -n <namespace>

# Prometheus 연결 확인
kubectl exec -n <namespace> <pod> -- \
  curl -s http://prometheus-operated.monitoring.svc.cluster.local:9090/-/healthy

# 분석 실패 시 수동 롤백
kubectl argo rollouts abort <rollout-name> -n <namespace>
```

### 7.7 OpenTofu apply 실패

```bash
# 방화벽 룰 레이스 컨디션 (병렬 생성 오류)
cd environments && \
  AWS_ACCESS_KEY_ID="$SCP_TF_ACCESS_KEY" \
  AWS_SECRET_ACCESS_KEY="$SCP_TF_SECRET_KEY" \
  tofu apply -var-file=dev.tfvars -parallelism=1

# 상태 잠금 강제 해제 (주의: 다른 apply가 실행 중이 아닌지 확인 후)
tofu force-unlock <lock-id>

# 특정 리소스만 재적용
tofu apply -target=module.security -var-file=dev.tfvars

# 상태 파일 확인
tofu show
tofu state list
```

---

## 8. 환경별 플레이스홀더 교체 체크리스트

> **클러스터 접근 후 반드시 확인하고 실제 값으로 교체하세요.**
> 완료한 항목은 `cluster-services/TODO.md`에서 체크하세요.

### 8.1 네트워크/DNS (최우선)

| # | 파일 | 플레이스홀더 | 확인 방법 | 교체 대상 |
|---|------|------------|----------|---------|
| 1 | `cluster-services/coredns/coredns-custom-cm.yaml` | `__SCP_DNS_SERVER_1__`, `__SCP_DNS_SERVER_2__` | `kubectl describe cm coredns -n kube-system \| grep forward` | SCP 내부 DNS IP |
| 2 | `cluster-services/coredns/coredns-custom-cm.yaml` | `__HARBOR_INTERNAL_IP__` | SCP 콘솔 → Harbor 서버 IP | registry.example.com 실제 IP |
| 3 | `cluster-services/coredns/coredns-custom-cm.yaml` | `__GITLAB_INTERNAL_IP__` | SCP 콘솔 → GitLab 서버 IP | git.example.com 실제 IP |

### 8.2 스토리지

| # | 파일 | 플레이스홀더 | 확인 방법 | 비고 |
|---|------|------------|----------|------|
| 4 | `cluster-services/storage/storageclasses.yaml` | `blockstorage.csi.samsungcloud.com` | `kubectl get sc bs-sc -o yaml \| grep provisioner` | SCP SKE 기본값과 동일하면 수정 불필요 |
| 5 | `cluster-services/storage/storageclasses.yaml` | `cluster.local/nfs-subdir-external-provisioner` | `kubectl get sc nfs-subdir-external-sc -o yaml \| grep provisioner` | SCP SKE 기본값과 동일하면 수정 불필요 |
| 6 | `cluster-services/storage/volume-snapshot-class.yaml` | `blockstorage.csi.samsungcloud.com` | `kubectl get csidriver` | StorageClass driver와 일치해야 함 |

### 8.3 인증서 도메인

| # | 파일 | 플레이스홀더 | 교체 대상 |
|---|------|------------|---------|
| 7 | `cluster-services/cert-manager/certificates/argocd-tls.yaml` | `argocd.example.com` | 실제 ArgoCD 접근 도메인 |
| 8 | `cluster-services/cert-manager/certificates/vault-tls.yaml` | (Vault UI 외부 접근 주소) | Vault UI 외부 노출 시 dnsNames에 추가 |

### 8.4 이미지 태그 (harbor 미러링 확인 후)

| # | 파일 | 플레이스홀더 | 확인 방법 |
|---|------|------------|---------|
| 9 | `cluster-services/argocd/helm-values.yaml` | `v2.13.3` | harbor에 ArgoCD 이미지 미러링 후 실제 태그 확인 |
| 10 | `cluster-services/argo-rollouts/helm-values.yaml` | `v1.7.2` | harbor에 Argo Rollouts 이미지 미러링 후 실제 태그 확인 |

### 8.5 시크릿/토큰 (ESO 연동으로 자동 주입)

| # | 파일 | 플레이스홀더 | Vault 경로 | 처리 방법 |
|---|------|------------|-----------|---------|
| 11 | `cluster-services/argocd-image-updater/registries.yaml` | `PLACEHOLDER_REPLACE_VIA_ESO` | `scp/platform/harbor-robot-token` | ESO ExternalSecret으로 자동 주입 |
| 12 | `gitops-control-plane/argocd/argocd-notifications-secret.yaml` | `PLACEHOLDER_REPLACE_VIA_ESO` | `scp/platform/slack-token` | ESO ExternalSecret으로 자동 주입 |
| 13 | `cluster-services/argocd/oci-helm-registry-secret.yaml` | `SCR_ACCESS_KEY_ID_PLACEHOLDER`, `SCR_SECRET_ACCESS_KEY_PLACEHOLDER` | SCP Object Storage 자격증명 | ESO 또는 수동 교체 |

### 8.6 RBAC 그룹 (SCP IAM 그룹에 맞게 교체)

| # | 파일 | 교체 대상 |
|---|------|---------|
| 14 | `cluster-services/rbac/platform-admin-binding.yaml` | `subjects[].name`: 실제 플랫폼 팀 그룹/사용자 |
| 15 | `cluster-services/rbac/dev-team-binding.yaml` | `subjects[].name`: 실제 dev 팀 그룹 |
| 16 | `cluster-services/rbac/staging-team-binding.yaml` | `subjects[].name`: 실제 staging 팀 그룹 |
| 17 | `cluster-services/rbac/prod-team-binding.yaml` | `subjects[].name`: 실제 prod-ops 팀 그룹 |

### 8.7 OpenTofu outputs (선택사항)

| # | 파일 | 현황 | 처리 방법 |
|---|------|------|---------|
| 18 | `modules/ske-cluster/outputs.tf` | kubeconfig output 미구현 | SCP Provider가 kubeconfig 출력을 지원하면 `output "cluster_kubeconfig"` 추가로 자동화 가능. 현재는 SCP 콘솔에서 수동 다운로드 |

---

## 9. 런북 색인

장애 상황별 대응 절차는 아래 런북을 참조하세요:

| 상황 | 런북 |
|------|------|
| Vault Sealed 상태 | [docs/runbooks/vault-unseal.md](runbooks/vault-unseal.md) |
| 인증서 만료/오류 | [docs/runbooks/certificate-rotation.md](runbooks/certificate-rotation.md) |
| ArgoCD 장애/재설치 | [docs/runbooks/argocd-disaster-recovery.md](runbooks/argocd-disaster-recovery.md) |
| 클러스터 노드 장애 | [docs/runbooks/cluster-recovery.md](runbooks/cluster-recovery.md) |
| 데이터베이스 장애 전환 | [docs/runbooks/database-failover.md](runbooks/database-failover.md) |

### 긴급 연락처

| 대상 | 방법 |
|------|------|
| SCP 인프라 장애 (etcd, 노드 교체 등) | SCP 지원팀 `support@samsungsds.com` |
| SCP SKE 관리형 클러스터 문제 | SKE는 관리형 서비스 — etcd 직접 접근 불가, SCP 지원팀 연락 |
| Slack 알림 채널 | `#platform-alerts` (장애), `#platform-deploy` (배포) |

---

## 참고 자료

| 주제 | 링크 |
|------|------|
| Kubernetes 공식 문서 | https://kubernetes.io/docs |
| ArgoCD 문서 | https://argo-cd.readthedocs.io |
| Kyverno 정책 라이브러리 | https://kyverno.io/policies |
| Istio Ambient Mesh | https://istio.io/latest/docs/ambient |
| OpenBao (Vault 포크) | https://openbao.org/docs |
| External Secrets Operator | https://external-secrets.io |
| Argo Rollouts | https://argoproj.github.io/rollouts |
| cert-manager | https://cert-manager.io/docs |
| OpenTofu | https://opentofu.org/docs |
| SCP Terraform Provider | https://github.com/SamsungSDSCloud/terraform-provider-samsungcloudplatformv2 |
| SCP 아키텍처 상세 | [ARCHITECTURE.md](ARCHITECTURE.md) |
| SCP 보안 정책 | [SECURITY.md](SECURITY.md) |
| 브랜치 전략 | [BRANCHING.md](BRANCHING.md) |
| 프로비저닝 이슈 | [provisioning-issues.md](provisioning-issues.md) |
