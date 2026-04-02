# SCP GitOps 인프라 프로비저닝 가이드

> Samsung Cloud Platform(SCP) 기반 독립 환경 GitOps 인프라를 처음부터 구성하는 단계별 가이드입니다.
> 각 환경(dev / staging / prod)은 완전히 독립된 VPC, SKE 클러스터, Argo CD 인스턴스를 가집니다.
>
> **보안 정책** 전반은 [CLAUDE.md](../CLAUDE.md)를 참조하세요.
> **발생 이슈 및 해결법**은 [provisioning-issues.md](./provisioning-issues.md)를 참조하세요.

---

## 목차

0. [Step 0: 환경 준비 — SCP 콘솔 사전 작업](#step-0-환경-준비--scp-콘솔-사전-작업)
1. [사전 준비 — 로컬 도구 설치 및 자격증명](#1-사전-준비)
2. [OpenTofu 백엔드 버킷 생성](#2-opentofu-백엔드-버킷-생성)
3. [SCP 인프라 프로비저닝 (OpenTofu)](#3-scp-인프라-프로비저닝-opentofu)
4. [SKE 클러스터 접속 설정](#4-ske-클러스터-접속-설정)
5. [Argo CD 설치](#5-argo-cd-설치)
6. [GitLab 연결 및 시크릿 설정](#6-gitlab-연결-및-시크릿-설정)
7. [App-of-Apps 부트스트랩](#7-app-of-apps-부트스트랩)
8. [cluster-services 배포](#8-cluster-services-배포)
9. [SCP Container Registry 설정](#9-scp-container-registry-설정)
10. [정책 엔진 활성화](#10-정책-엔진-활성화)
11. [앱 매니페스트 배포 확인](#11-앱-매니페스트-배포-확인)
12. [환경별 차이점](#12-환경별-차이점)
13. [최종 검증 체크리스트](#13-최종-검증-체크리스트)

---

## Step 0: 환경 준비 — SCP 콘솔 사전 작업

> **소요 시간**: 30분 ~ 1시간 (계정 권한 상태에 따라 다름)
> 아래 항목은 OpenTofu로 자동화할 수 없는 수동 작업입니다. 반드시 Step 1 이전에 완료하세요.

### 0-1. SCP 계정 및 권한 확인

SCP 콘솔(https://service.example-cloud.com)에서 아래 정보를 확인하고 기록합니다.

| 항목 | 확인 위치 | 기록값 |
|------|-----------|--------|
| `Account ID` | 콘솔 우측 상단 계정 정보 | `___________________` |
| `Project ID` | IAM → 프로젝트 목록 | `___________________` |
| IAM Access Key | IAM → 사용자 → 액세스 키 | `___________________` |
| IAM Secret Key | IAM → 사용자 → 액세스 키 생성 시 | `___________________` |

필요 IAM 권한 (최소):
- VPC / Subnet / IGW 생성·삭제
- SKE 클러스터 생성·삭제
- Security Group 생성·삭제
- Object Storage 버킷 생성·삭제
- DBaaS (EPAS, Redis) 생성·삭제
- VM (Bastion, Squid) 생성·삭제
- Load Balancer 생성·삭제
- Container Registry 생성·관리

### 0-2. 키페어 생성

> SCP 키페어는 API import가 미지원됩니다. 반드시 SCP 콘솔에서 생성하세요. ([P-23](./provisioning-issues.md#p-23--키페어-409-conflict--scp-콘솔에-이미-존재-import-미지원))

SCP 콘솔 → Compute → 키페어 → 생성:

| 환경 | 키페어 이름 | 다운로드 경로 |
|------|-------------|---------------|
| dev | `dev-k8s-keypair` | `~/.ssh/dev-k8s-keypair.pem` |
| staging | `staging-k8s-keypair` | `~/.ssh/staging-k8s-keypair.pem` |
| prod | `prod-k8s-keypair` | `~/.ssh/prod-k8s-keypair.pem` |

```bash
chmod 400 ~/.ssh/dev-k8s-keypair.pem
```

### 0-3. VM 이미지 ID 확인

> SCP 이미지 ID는 리전·계정마다 다릅니다. Terraform data source 필터가 매칭되지 않을 경우 콘솔에서 직접 ID를 확인하세요. ([P-22](./provisioning-issues.md#p-22--ubuntu-이미지-data-source-필터-미매칭--vm-image_id---빈-문자열), [docs/guides/image-id-guide.md](./guides/image-id-guide.md))

SCP 콘솔 → Compute → 이미지 → 공개 이미지에서 확인:

| 항목 | 권장 이미지 | Image ID |
|------|-------------|----------|
| Bastion / Squid VM | Ubuntu 22.04 LTS | `___________________` |

### 0-4. SKE 지원 Kubernetes 버전 확인

> SCP SKE는 지원하는 K8s 버전이 제한적입니다. 반드시 콘솔에서 지원 버전을 확인 후 `tfvars`에 기입하세요. ([P-17](./provisioning-issues.md#p-17--ske-클러스터-k8s-버전-v1280-미지원-404), [P-21](./provisioning-issues.md#p-21--ske-k8s-v1335-미지원-가능성-404))

SCP 콘솔 → SKE → 클러스터 생성 → 버전 드롭다운에서 지원 버전 목록 확인.
버전 형식: `v1.32.8` (`v` 접두어 필수).

### 0-5. (선택) Object Storage 볼륨 ID 확인

SKE 클러스터에 연결할 스토리지 볼륨이 필요한 경우:
SCP 콘솔 → Storage → Block Storage에서 볼륨을 사전 생성하고 ID를 기록합니다.

### 0-6. (선택) IGW 방화벽 사이즈 업그레이드

> 기본 방화벽 사이즈(exsmall)는 룰 최대 5개로 제한됩니다. 다수의 방화벽 규칙이 필요한 경우 반드시 사전 업그레이드하세요. ([P-46](./provisioning-issues.md#p-46--igw-방화벽-exsmall-사이즈--최대-룰-5개-제한))

SCP 콘솔 → Network → Internet Gateway → 방화벽 사이즈 → `small` 이상으로 변경.

### 사전 확보 정보 체크리스트

프로비저닝 시작 전 아래 항목을 모두 확보했는지 확인합니다:

- [ ] SCP Account ID
- [ ] SCP Project ID
- [ ] IAM Access Key / Secret Key (충분한 권한 보유)
- [ ] 환경별 키페어 생성 완료 및 PEM 파일 다운로드
- [ ] Ubuntu 22.04 LTS 이미지 ID 확인
- [ ] SKE 지원 K8s 버전 확인
- [ ] 관리자 IP CIDR 확인 (`admin_cidr` 변수용)
- [ ] (선택) Block Storage 볼륨 ID

---

## 1. 사전 준비

> **소요 시간**: 15분 ~ 30분

### 1-1. 필수 도구 설치

```bash
# macOS
brew install opentofu kubectl argocd helm tflint
pip install checkov
```

> Windows / Linux 설치 방법은 각 도구 공식 문서를 참조하세요.
> ([OpenTofu](https://opentofu.org/docs/intro/install/), [kubectl](https://kubernetes.io/docs/tasks/tools/), [Helm](https://helm.sh/docs/intro/install/), [Argo CD CLI](https://argo-cd.readthedocs.io/en/stable/cli_installation/))

최소 권장 버전:

| 도구 | 최소 버전 |
|------|-----------|
| tofu | 1.8.8 |
| kubectl | 1.32 |
| argocd | 2.14 |
| helm | 3.16 |
| opa | 0.66 |
| conftest | 0.58 |

### 검증 명령어

```bash
tofu version       # OpenTofu X.Y.Z
kubectl version --client
argocd version --client
helm version
opa version
conftest --version
```

### 1-2. SCP 자격 증명 설정

```bash
cat > ~/.scpconf << 'EOF'
[default]
auth_method = iam
access_key  = <SCP_ACCESS_KEY>
secret_key  = <SCP_SECRET_KEY>
project_id  = <SCP_PROJECT_ID>
region      = kr-west1
EOF
chmod 600 ~/.scpconf

# OpenTofu 백엔드용 환경변수 (Object Storage S3 호환)
export AWS_ACCESS_KEY_ID="<SCP_ACCESS_KEY>"
export AWS_SECRET_ACCESS_KEY="<SCP_SECRET_KEY>"
export TF_VAR_db_admin_password="<DB_ADMIN_PASSWORD>"
```

> **보안 주의**: 자격 증명을 코드에 절대 하드코딩하지 마세요.

### 검증 명령어

```bash
# ~/.scpconf 권한 확인
ls -la ~/.scpconf   # -rw------- 이어야 함

# 환경변수 확인 (값은 출력하지 않음)
[ -n "$AWS_ACCESS_KEY_ID" ] && echo "OK" || echo "MISSING"
[ -n "$AWS_SECRET_ACCESS_KEY" ] && echo "OK" || echo "MISSING"
[ -n "$TF_VAR_db_admin_password" ] && echo "OK" || echo "MISSING"
```

### 롤백 절차

이 단계는 로컬 설정만 변경하므로 별도 롤백 절차 없음.
자격증명 오류 시 `~/.scpconf` 파일을 수정하거나 환경변수를 재설정합니다.

---

## 2. OpenTofu 백엔드 버킷 생성

> **소요 시간**: 10분

OpenTofu 상태 파일을 저장할 SCP Object Storage 버킷을 **먼저** 수동으로 생성합니다.
(버킷이 없으면 `tofu init`이 실패합니다.)

SCP 콘솔 또는 CLI로 아래 3개 버킷을 생성합니다:

| 환경 | 버킷 이름 | 리전 |
|------|-----------|------|
| dev | `scp-gitops-tfstate-dev` | kr-west1 |
| staging | `scp-gitops-tfstate-staging` | kr-west1 |
| prod | `scp-gitops-tfstate-prod` | kr-west1 |

버킷 필수 설정: **버전 관리 활성화**, **AES256 서버 측 암호화**, **퍼블릭 액세스 차단**

`environments/{env}/backend.tf` 참조:

```hcl
terraform {
  backend "s3" {
    endpoints = {
      s3 = "https://service.example-cloud.com"
    }
    bucket                      = "scp-gitops-tfstate-dev"
    key                         = "dev/terraform.tfstate"
    region                      = "kr-west1"
    encrypt                     = true
    sse_algorithm               = "AES256"
    force_path_style            = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
  }
}
```

### 검증 명령어

```bash
# SCP CLI로 버킷 존재 확인
scp obs list-buckets | grep scp-gitops-tfstate

# 또는 tofu init으로 백엔드 연결 테스트 (Step 3-2 초기화와 동일)
cd environments && \
  AWS_ACCESS_KEY_ID="$SCP_TF_ACCESS_KEY" \
  AWS_SECRET_ACCESS_KEY="$SCP_TF_SECRET_KEY" \
  tofu init -backend-config=dev/backend.tf
```

### 롤백 절차

`tofu init`이 실패하는 경우:
1. SCP 콘솔에서 버킷 생성 여부 재확인
2. 버킷 이름이 `backend.tf`의 `bucket` 값과 일치하는지 확인
3. `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` 환경변수 재설정

---

## 3. SCP 인프라 프로비저닝 (OpenTofu)

> **소요 시간**: dev 초기 적용 기준 60 ~ 90분 (SCP API 레이트 리밋으로 인해 parallelism=3 적용 시)

각 환경을 **dev → staging → prod** 순서로 프로비저닝합니다.

### 3-1. tfvars 작성

`environments/dev.tfvars` 핵심 항목 (전체 예시는 실제 파일 참조):

```hcl
environment = "dev"
account_id  = "<SCP_ACCOUNT_ID>"

# 네트워크 (⚠️ SCP VPC당 GENERAL 서브넷 최대 3개 제한)
vpc_name = "scp-gitops-dev-vpc"
vpc_cidr = "10.10.0.0/16"

# SKE 클러스터 (⚠️ 'v' 접두어 포함 필수, SCP 콘솔에서 지원 버전 확인)
cluster_name = "scp-gitops-dev-cluster"
k8s_version  = "v1.32.8"

# 접근 제어
admin_cidr       = "<관리자_IP>/32"
user_access_cidr = ["<사용자_CIDR>/24"]

# 키페어 / 이미지 ID (Step 0에서 사전 확보)
default_keypair_name = "dev-k8s-keypair"
bastion_image_id     = "<SCP_Ubuntu_Image_ID>"

# DB (SCP DBaaS 서버 타입 형식: db1v{vCore}m{GB})
db_spec           = "db1v2m4"
db_storage_size   = 100
db_admin_password = "<DB_ADMIN_PASSWORD>"
```

> 노드 풀 상세 설정 및 Squid 설정은 `environments/dev.tfvars` 실제 파일을 참조하세요.

### 3-2. 초기화 및 검증

```bash
export ENV=dev   # dev | staging | prod

/usr/bin/make init ENV=$ENV      # 백엔드 연결 및 Provider 다운로드
/usr/bin/make validate           # 포맷 및 유효성 검사
/usr/bin/make security-scan      # 보안 스캔 (배포 전 필수)
/usr/bin/make plan ENV=$ENV      # 변경 사항 미리보기
```

### 검증 명령어 (init 후)

```bash
# Provider 다운로드 확인
ls environments/.terraform/providers/

# plan 출력에서 리소스 수 확인 (dev 기준 약 80~120개)
/usr/bin/make plan ENV=dev 2>&1 | tail -5
# 예상 출력: "Plan: 111 to add, 0 to change, 0 to destroy."
```

### 3-3. 인프라 구성 요소 및 적용

`environments/dev/main.tf` 기준 모듈 목록:

| 모듈 | 리소스 | 의존성 |
|------|--------|--------|
| `module.vpc` | VPC + 서브넷 + IGW | — |
| `module.sg_*` | 보안 그룹 (K8s/DB/Bastion/Squid/User LB) | vpc |
| `module.ske_cluster` | SKE Kubernetes 클러스터 | vpc, sg_k8s_nodes |
| `module.database_epas` | EPAS(PostgreSQL 호환) DB | vpc, sg_db |
| `module.database_redis` | Redis 캐시 | vpc, sg_db |
| `module.bastion_*` | Bastion-WAS / Bastion-DB | vpc, sg_bastion_* |
| `module.squid_proxy` | Squid Proxy VM | vpc |
| `module.load_balancer_*` | Squid 내부 LB / User LB | vpc, 해당 서비스 |

```bash
/usr/bin/make apply ENV=$ENV     # 전체 적용 (parallelism=3 자동 적용)
/usr/bin/make output ENV=$ENV    # 완료 후 출력값 확인
```

주요 출력값: `ske_cluster_endpoint`, `vpc_id`, `bastion_public_ip`

### 검증 명령어 (apply 후)

```bash
# 상태 파일 리소스 수 확인
cd environments && tofu state list | wc -l

# 주요 출력값 확인
/usr/bin/make output ENV=$ENV | grep -E "ske_cluster_endpoint|vpc_id|bastion_public_ip"

# SCP 콘솔에서 클러스터 상태 확인 (Running이어야 함)
```

### 롤백 절차

```bash
# 특정 리소스만 삭제
cd environments && tofu destroy -target=module.ske_cluster -var-file=dev.tfvars

# 전체 환경 삭제 (주의: 데이터 손실)
/usr/bin/make destroy ENV=dev

# state에서 stale 리소스 제거 (실제 리소스 삭제 없이 state만 정리)
cd environments && tofu state rm <RESOURCE_ADDRESS>
```

> **자주 발생하는 오류**: `docs/provisioning-issues.md` FAQ 섹션을 먼저 확인하세요.
> 특히 API 429 (parallelism 초과), VM ACTIVE 미전환, account_id 설정 오류가 빈번합니다.

---

## 4. SKE 클러스터 접속 설정

> **소요 시간**: 10분

```bash
# SCP CLI로 kubeconfig 다운로드
scp ske get-kubeconfig \
  --cluster-name dev-ske \
  --region KR-1 \
  --output ~/.kube/config-dev

# 환경별 kubeconfig 병합 및 컨텍스트 전환
export KUBECONFIG=~/.kube/config-dev:~/.kube/config-staging:~/.kube/config-prod
kubectl config use-context dev-ske

# 접속 확인 (모두 Ready여야 함)
kubectl get nodes -o wide
```

### 검증 명령어

```bash
# 모든 노드가 Ready 상태인지 확인
kubectl get nodes -o wide | grep -v Ready
# 출력이 없으면 전체 노드 Ready

# API 서버 버전 확인
kubectl version --short
```

### 롤백 절차

접속 실패 시:
1. `admin_cidr` 값이 현재 로컬 IP를 포함하는지 확인
2. Bastion 호스트를 통한 터널링 설정 확인:
   ```bash
   ssh -i ~/.ssh/dev-k8s-keypair.pem -L 6443:<SKE_ENDPOINT>:6443 ubuntu@<BASTION_IP>
   ```
3. SCP 콘솔에서 SKE 클러스터 상태(Running) 확인

---

## 5. Argo CD 설치

> **소요 시간**: 15 ~ 20분

각 환경 클러스터에 **독립적으로** Argo CD를 설치합니다.

```bash
# Kustomize 적용
kubectl apply -k gitops-control-plane/argocd/
kubectl rollout status deployment argocd-server -n argocd

# 초기 관리자 비밀번호 조회
kubectl get secret argocd-initial-admin-secret \
  -n argocd \
  -o jsonpath="{.data.password}" | base64 -d; echo

# CLI 로그인 후 즉시 비밀번호 변경
argocd login argocd.${ENV}service.example.internal --username admin --password <초기_비밀번호>
argocd account update-password

# AppProject 적용
kubectl apply -f gitops-control-plane/projects/infra-project.yaml
kubectl apply -f gitops-control-plane/projects/platform-project.yaml
kubectl apply -f gitops-control-plane/projects/apps-project.yaml
```

### 검증 명령어

```bash
# 모든 Pod Running 확인
kubectl get pods -n argocd

# AppProject 생성 확인
kubectl get appproject -n argocd
# 예상: infra, platform, apps 3개

# Argo CD 서버 접속 테스트
argocd cluster list
```

### 롤백 절차

```bash
# Argo CD 재설치 (네임스페이스 삭제 후 재적용)
kubectl delete namespace argocd
kubectl apply -k gitops-control-plane/argocd/
```

> **주의**: Argo CD 삭제 시 관리 중인 Application 리소스도 함께 삭제됩니다.

---

## 6. GitLab 연결 및 시크릿 설정

> **소요 시간**: 10 ~ 15분

```bash
# GitLab Personal Access Token (read_repository 권한)
kubectl create secret generic argocd-repo-secret \
  -n argocd \
  --from-literal=username=<GITLAB_USERNAME> \
  --from-literal=password=<GITLAB_TOKEN>
kubectl label secret argocd-repo-secret -n argocd \
  "argocd.argoproj.io/secret-type=repository"

# Harbor 레지스트리 시크릿
kubectl create secret generic argocd-helm-secret \
  -n argocd \
  --from-literal=username=<HARBOR_USERNAME> \
  --from-literal=password=<HARBOR_TOKEN>
```

`gitops-control-plane/argocd/argocd-cm.yaml`에서 환경별 URL 수정 후 적용:

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| `url` | `argocd.service.example.internal` | `argocd.service.example.internal` | `argocd.service.example.internal` |
| `repositories.url` | `scp-gitops-dev.git` | `scp-gitops-staging.git` | `scp-gitops-prod.git` |

```bash
kubectl apply -f gitops-control-plane/argocd/argocd-cm.yaml
kubectl apply -f gitops-control-plane/argocd/argocd-rbac-cm.yaml
```

### 검증 명령어

```bash
# GitLab 저장소 연결 상태 확인
argocd repo list
# 예상: CONNECTION STATUS = Successful

# Harbor 연결 확인
argocd repo list --type helm
```

### 롤백 절차

연결 실패 시:
```bash
# 시크릿 삭제 후 재생성
kubectl delete secret argocd-repo-secret -n argocd
# 토큰 권한 및 URL 재확인 후 재생성
```

---

## 7. App-of-Apps 부트스트랩

> **소요 시간**: 10 ~ 15분

```mermaid
flowchart TD
    ROOT["app-of-apps\n(gitops-control-plane/apps/)"]
    ROOT -->|관리| AS1["ApplicationSet: infra"]
    ROOT -->|관리| AS2["ApplicationSet: services"]
    ROOT -->|관리| AS3["ApplicationSet: apps"]
    AS1 --> E1["VPC, SKE 네트워크"]
    AS2 --> E2["Istio, Kyverno, OpenBao, SigNoz"]
    AS3 --> E3["애플리케이션 워크로드"]
```

```bash
kubectl apply -f gitops-control-plane/apps/app-of-apps.yaml
argocd app sync app-of-apps
kubectl get applicationsets -n argocd   # infra, services, apps 3개 확인
```

### 검증 명령어

```bash
# app-of-apps 상태 확인 (Healthy + Synced여야 함)
argocd app get app-of-apps

# ApplicationSet 3개 확인
kubectl get applicationsets -n argocd
# 예상: infra, services, apps

# 생성된 Application 목록 확인
argocd app list
```

### 롤백 절차

```bash
# app-of-apps만 삭제 (하위 Application은 유지됨 — cascade=false)
argocd app delete app-of-apps --cascade=false

# 하위 ApplicationSet 포함 전체 삭제
argocd app delete app-of-apps --cascade=true
```

---

## 8. cluster-services 배포

> **소요 시간**: 30 ~ 45분 (Helm 차트 업로드 포함)

### 8-1. Helm 차트 Bootstrap (최초 1회)

cluster-services Helm 기반 서비스 배포 전 **SCP Container Registry(OCI)에 차트를 업로드**해야 합니다.

```bash
export OCI_HELM_PUBLIC_ENDPOINT=<SCR_PUBLIC_ENDPOINT>   # 운영자 push용
export OCI_HELM_PRIVATE_ENDPOINT=<SCR_PRIVATE_ENDPOINT> # 클러스터 pull용
export SCR_ACCESS_KEY_ID=<SCP_IAM_ACCESS_KEY_ID>
export SCR_SECRET_ACCESS_KEY=<SCP_IAM_SECRET_ACCESS_KEY>
export SQUID_PROXY=http://<squid-vm-ip>:43128

# 차트 업로드 + Argo CD OCI 레지스트리 등록
./scripts/bootstrap-helm-charts.sh
```

업로드 차트 목록:

| 차트 | 버전 |
|------|------|
| openbao | 0.9.0 |
| signoz | 0.110.1 |
| k8s-infra | 0.13.2 |
| opentelemetry-collector | 0.108.0 |
| istio/base, istiod, gateway | 1.29.0 |

> 차트 다운로드는 Squid 프록시(포트 43128)를 경유합니다. Squid 화이트리스트에 각 업스트림 도메인이 허용되어 있어야 합니다.

### 검증 명령어 (Helm 차트 업로드 후)

```bash
# OCI 레지스트리에 차트 존재 확인
helm show chart oci://<OCI_HELM_PRIVATE_ENDPOINT>/openbao --version 0.9.0

# Argo CD에 OCI 레지스트리 등록 확인
argocd repo list --type helm
```

### 8-2. 서비스 배포 순서

```
1. Istio (서비스 메시)          cluster-services/service-mesh/
2. OpenBao (시크릿 관리)        cluster-services/openbao/
3. External Secrets Operator   cluster-services/secrets/
4. SigNoz (옵저버빌리티)        cluster-services/monitoring/
5. Logging 네임스페이스         cluster-services/logging/
```

```bash
kubectl apply -k cluster-services/service-mesh/
kubectl apply -k cluster-services/secrets/

# OpenBao 초기화 (최초 1회)
kubectl exec -n openbao openbao-0 -- bao operator init \
  -key-shares=5 -key-threshold=3 -format=json > /tmp/openbao-init.json

# OpenBao Unseal (Unseal Key 3개 사용)
for i in 1 2 3; do
  kubectl exec -n openbao openbao-0 -- bao operator unseal <UNSEAL_KEY_$i>
done

kubectl apply -k cluster-services/monitoring/
kubectl apply -k cluster-services/logging/
```

> **중요**: OpenBao Unseal Key와 Root Token은 SCP Object Storage에 암호화 저장하세요.

### 검증 명령어

```bash
# Istio 상태 확인
kubectl get pods -n istio-system

# OpenBao 상태 확인 (sealed: false여야 함)
kubectl exec -n openbao openbao-0 -- bao status | grep Sealed

# External Secrets 연결 확인
kubectl get secretstores -A

# SigNoz 상태 확인
kubectl get pods -n monitoring | grep -v Running
```

### 롤백 절차

```bash
# OpenBao 재초기화 필요 시 (데이터 손실 — 주의)
kubectl delete pvc -n openbao -l app.kubernetes.io/name=openbao
kubectl delete pod -n openbao openbao-0

# Istio 제거 (서비스 메시 의존 서비스 중단 가능)
kubectl delete -k cluster-services/service-mesh/
```

---

## 9. SCP Container Registry 설정

> **소요 시간**: 20 ~ 30분

> SCP Provider v2는 Container Registry 리소스를 제공하지 않습니다. 레지스트리/리포지토리 생성은 **SCP 콘솔에서 수동으로** 진행합니다.

### 9-1. 레지스트리 생성 (SCP 콘솔)

각 환경별로 독립된 레지스트리를 생성합니다:

| 항목 | 권장 값 |
|------|---------|
| 레지스트리 이름 | `k8smirror-dev` / `k8smirror-staging` / `k8smirror-prod` |
| 리전 | `kr-west1` |
| 엔드포인트 유형 | Private + Public (클러스터는 Private만 사용) |

생성 후 **Private endpoint** 값을 기록합니다 (형식: `<이름>-<id>service.example-cloud.com`).

### 9-2. 이미지 동기화

SCP Container Registry는 pull-through proxy를 지원하지 않습니다. CI/CD 파이프라인 또는 수동으로 Squid를 경유해 pull 후 push해야 합니다:

```bash
export HTTPS_PROXY=http://<SQUID_INTERNAL_LB_IP>:43128
docker pull registry.k8s.io/pause:3.9
docker tag registry.k8s.io/pause:3.9 <SCR_PRIVATE_ENDPOINT>/k8s/pause:3.9
docker push <SCR_PRIVATE_ENDPOINT>/k8s/pause:3.9
```

### 9-3. Kubernetes 시크릿 및 Argo CD 엔드포인트 설정

```bash
# imagePullSecret 등록 (필요한 네임스페이스마다 적용)
kubectl create secret docker-registry scp-registry-pull-secret \
  --docker-server=<SCR_PRIVATE_ENDPOINT> \
  --docker-username=<SCP_ACCESS_KEY> \
  --docker-password=<SCP_SECRET_KEY> \
  --namespace=registry-mirror
```

`cluster-services/registry-mirror/argocd-application.yaml`의 `kustomize.patches`에 환경별 private endpoint를 설정합니다:

```yaml
source:
  kustomize:
    patches:
      - target:
          kind: ConfigMap
          name: scp-registry-config
        patch: |
          - op: replace
            path: /data/endpoint
            value: "<SCR_PRIVATE_ENDPOINT>"
```

```bash
argocd app sync registry-mirror-dev
argocd app sync registry-mirror-staging
# prod는 수동 승인 후 실행

kubectl get daemonset -n registry-mirror
kubectl get pods -n registry-mirror -o wide
```

### 검증 명령어

```bash
# DaemonSet이 모든 노드에 배포되었는지 확인
kubectl get daemonset -n registry-mirror
# DESIRED == READY여야 함

# 이미지 pull 테스트
kubectl run test-pull --image=<SCR_PRIVATE_ENDPOINT>/k8s/pause:3.9 \
  --restart=Never -n registry-mirror
kubectl get pod test-pull -n registry-mirror
kubectl delete pod test-pull -n registry-mirror
```

### 롤백 절차

```bash
# imagePullSecret 재생성
kubectl delete secret scp-registry-pull-secret -n registry-mirror
kubectl create secret docker-registry scp-registry-pull-secret ...

# registry-mirror DaemonSet 재배포
argocd app sync registry-mirror-dev --force
```

---

## 10. 정책 엔진 활성화

> **소요 시간**: 10 ~ 15분

```bash
# Kyverno 정책 적용
kubectl apply -f policies/kyverno/
kubectl get clusterpolicy

# OPA 단위 테스트 및 Conftest 검증
/usr/bin/make policy-test
/usr/bin/make plan ENV=$ENV

# 네임스페이스 레이블 설정 (OPA 정책 환경 감지용)
for ns in default monitoring istio-system argocd; do
  kubectl label namespace $ns environment=$ENV
done
for ns in database storage analytics; do
  kubectl label namespace $ns data-tier=true
done
```

### 검증 명령어

```bash
# Kyverno 정책 목록 및 상태 확인
kubectl get clusterpolicy
# READY = True여야 함

# OPA 단위 테스트 통과 확인
opa test policies/opa/ -v 2>&1 | tail -5
# 예상: PASS: N/N

# 정책 위반 시뮬레이션 (거부 확인)
kubectl run test-privileged --image=registry.example.com/test:1.0.0 \
  --overrides='{"spec":{"containers":[{"name":"c","securityContext":{"privileged":true}}]}}' \
  --restart=Never --dry-run=server
# 예상: Kyverno가 거부 메시지 반환
```

### 롤백 절차

```bash
# 특정 정책 비활성화 (audit 모드로 전환)
kubectl patch clusterpolicy restrict-privileged-containers \
  -p '{"spec":{"validationFailureAction":"audit"}}' --type=merge

# 정책 전체 제거 (테스트 환경에서만)
kubectl delete -f policies/kyverno/
```

---

## 11. 앱 매니페스트 배포 확인

> **소요 시간**: 10 ~ 20분

```bash
argocd app sync scp-$ENV-cluster-services
argocd app sync scp-$ENV-app-manifests
/usr/bin/make argocd-status ENV=$ENV

kubectl get pods -A | grep -vE "Running|Completed"
kubectl get svc istio-ingressgateway -n istio-system
```

### 검증 명령어

```bash
# 모든 Application Healthy + Synced 확인
argocd app list | grep -vE "Healthy.*Synced"
# 출력이 없으면 모두 정상

# 비정상 Pod 확인
kubectl get pods -A | grep -vE "Running|Completed|Pending"

# Ingress Gateway External IP 확인
kubectl get svc istio-ingressgateway -n istio-system -o jsonpath='{.status.loadBalancer.ingress[0].ip}'
```

### 롤백 절차

```bash
# 특정 앱만 이전 버전으로 롤백
argocd app rollback scp-$ENV-app-manifests

# 강제 동기화 (OutOfSync 상태 해소)
argocd app sync scp-$ENV-app-manifests --force
```

---

## 12. 환경별 차이점

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| **NAT Gateway** | ❌ (Squid 대체) | ✅ | ✅ |
| **SKE 공개 엔드포인트** | ✅ | ❌ | ❌ |
| **DB HA** | ❌ | ✅ | ✅ |
| **Redis 클러스터** | ❌ (단일) | ✅ | ✅ |
| **백업 보관** | 3일 | 7일 | 30일 |
| **Argo CD 자동 동기화** | ✅ 자동 | ✅ 자동 | ❌ 수동 |
| **prevent_destroy** | ❌ | ❌ | ✅ |
| **배포 트리거** | PR merge | PR merge | `v*.*.*` 태그 |

### prod 배포 절차

```bash
git tag v1.0.0 && git push origin v1.0.0
# GitLab CI 파이프라인 → 승인 게이트 통과 후
argocd app sync scp-prod-app-manifests --revision v1.0.0
```

---

## 13. 최종 검증 체크리스트

### 인프라 레이어

- [ ] Object Storage 버킷 3개 생성 완료 (암호화, 버전 관리 활성화)
- [ ] `tofu apply` 성공 (dev → staging → prod)
- [ ] SKE 클러스터 노드 모두 Ready 상태
- [ ] Bastion을 통한 클러스터 API 접속 가능
- [ ] Squid Proxy를 통한 외부 통신 동작 확인

### GitOps 레이어

- [ ] Argo CD 모든 Pod Running 상태
- [ ] GitLab 저장소 연결 성공 (`argocd repo list`)
- [ ] SCP CR OCI Helm Bootstrap 완료
- [ ] App-of-Apps 동기화 완료 (Healthy + Synced)
- [ ] ApplicationSet 3개 생성 확인 (infra, services, apps)

### SCP Container Registry 레이어

- [ ] 환경별 Container Registry 생성 완료 (dev / staging / prod)
- [ ] 각 레지스트리 Private endpoint 확인 및 기록
- [ ] `imagePullSecret` 등록 완료
- [ ] `argocd-application.yaml`에 환경별 private endpoint 설정 완료
- [ ] 필수 K8s 이미지 SCP 레지스트리에 push 완료 (pause, coredns 등)
- [ ] `registry-mirror` DaemonSet 모든 노드 Ready 상태
- [ ] containerd 미러 설정 적용 확인

### 보안 레이어

- [ ] OpenBao 초기화 및 Unseal 완료
- [ ] External Secrets → OpenBao 연결 동작
- [ ] Kyverno 정책 적용 확인 (`kubectl get clusterpolicy`)
- [ ] OPA 정책 테스트 통과 (`/usr/bin/make policy-test`)
- [ ] 모든 Pod SecurityContext 설정 확인

### 관측성 레이어

- [ ] SigNoz UI 접속 가능
- [ ] 노드 메트릭 수집 확인 (k8s-infra DaemonSet)
- [ ] Istio 서비스 메시 활성화 확인

### SCP 보안 요구사항

- [ ] 모든 리소스 리전: kr-west1 또는 kr-east1
- [ ] 필수 태그 포함: `environment`, `team`, `managed-by`
- [ ] 자격 증명 코드 하드코딩 없음
- [ ] prod critical 리소스 `prevent_destroy = true` 확인
- [ ] 상태 파일 암호화 (`encrypt = true`)

---

## 참고 문서

- [아키텍처 상세](./ARCHITECTURE.md)
- [네트워크 설계](./NETWORK.md)
- [자주 발생하는 이슈](./provisioning-issues.md)
- [이미지 ID 가이드](./guides/image-id-guide.md)
- [SCP Provider 공식 문서](https://registry.terraform.io/providers/SamsungSDSCloud/samsungcloudplatformv2/latest/docs)
- [Argo CD 공식 문서](https://argo-cd.readthedocs.io/)
