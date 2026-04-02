# SCP GitOps — 루트 컨텍스트

Samsung Cloud Platform(SCP) 기반 GitOps 인프라. ArgoCD로 Kubernetes 워크로드 관리.
각 환경(dev / staging / prod)은 완전히 독립된 VPC, SKE 클러스터, Argo CD 인스턴스를 가집니다.

---

## 디렉토리 역할

| 디렉토리 | 역할 | 주요 파일 |
|----------|------|-----------|
| `environments/` | dev/staging/prod OpenTofu 환경 설정 | `{env}.tfvars`, `main.tf`, `backend.tf`, `providers.tf` |
| `modules/` | 재사용 가능 Terraform 모듈 | `vpc/`, `ske-cluster/`, `security/`, `environment/`, `bastion/`, `database/`, `load-balancer/` |
| `policies/` | OPA/Kyverno/Conftest 정책 — CI 게이트 역할 | `opa/*.rego`, `kyverno/*.yaml`, `conftest/terraform/*.rego` |
| `cluster-services/` | ArgoCD + 클러스터 컴포넌트 Helm/Kustomize | `argocd/`, `openbao/`, `monitoring/`, `service-mesh/`, `secrets/` |
| `app-manifests/` | 워크로드 애플리케이션 매니페스트 | 각 앱별 Kustomize 디렉토리 |
| `gitops-control-plane/` | Argo CD AppProject, App-of-Apps, argocd-cm | `apps/`, `projects/`, `argocd/` |
| `docs/` | 운영·아키텍처·보안 문서 | `PROVISIONING.md`, `provisioning-issues.md`, `ARCHITECTURE.md` |
| `scripts/` | 부트스트랩 및 운영 스크립트 | `bootstrap-helm-charts.sh` |

---

## 핵심 제약 (모든 변경에 적용)

| 규칙 | 세부 사항 |
|------|-----------|
| **IaC 도구** | `tofu` (OpenTofu) 기본. `TF=terraform` 명시 시에만 Terraform |
| **허용 리전** | `kr-west1`, `kr-east1` 만. 다른 리전 리소스 생성 절대 금지 |
| **이미지 레지스트리** | `harbor.scp.internal` 만. `latest` 태그 금지 |
| **자격증명** | 환경변수 또는 `~/.scpconf` 만. 코드 하드코딩 절대 금지 |
| **컨테이너 보안** | `runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false` 필수 |
| **서버 타입** | `s1v{cpu}m{mem}` 형식 (예: `s1v2m4`). `s1.large` 형식 금지 |
| **DB 서버 타입** | `db1v{cpu}m{mem}` (표준) / `dbh2v{cpu}m{mem}` (대용량) |
| **문서·주석** | 한국어 작성 |
| **변수명** | Terraform: `snake_case`, K8s 리소스: `kebab-case`, YAML: 2칸 들여쓰기 |

---

## 주요 명령

```bash
# make 대신 반드시 /usr/bin/make 사용 (zsh autoload 충돌 방지)
/usr/bin/make validate ENV=dev        # IaC 포맷 및 유효성 검사
/usr/bin/make security-scan           # Checkov 보안 스캔 (배포 전 필수)
/usr/bin/make policy-test             # OPA + Conftest + Kyverno 정책 테스트
/usr/bin/make plan ENV=dev            # 변경 사항 미리보기 (parallelism=3 자동 적용)
/usr/bin/make apply ENV=dev           # 인프라 적용
/usr/bin/make help                    # 전체 명령어 목록

# tofu 직접 실행 (권장)
cd environments && \
  AWS_ACCESS_KEY_ID="$SCP_TF_ACCESS_KEY" \
  AWS_SECRET_ACCESS_KEY="$SCP_TF_SECRET_KEY" \
  tofu plan -parallelism=3 -var-file=dev.tfvars
```

> **중요**: SCP API는 레이트 리밋이 엄격합니다. `tofu plan/apply` 시 항상 `-parallelism=3` 옵션을 사용하세요.

---

## 자격증명 환경변수

| 변수 | 용도 |
|------|------|
| `SCP_TF_ACCESS_KEY` | SCP Provider 인증 (access key) |
| `SCP_TF_SECRET_KEY` | SCP Provider 인증 (secret key) |
| `AWS_ACCESS_KEY_ID` | S3 백엔드 인증 (`= SCP_TF_ACCESS_KEY`) |
| `AWS_SECRET_ACCESS_KEY` | S3 백엔드 인증 (`= SCP_TF_SECRET_KEY`) |
| `TF_VAR_db_admin_password` | DB 관리자 비밀번호 (필수) |

---

## 영역별 작업 지침

### IaC (environments/, modules/)

- **Provider**: `samsungcloudplatformv2` v3.1.7. `providers.tf`에 `account_id` 설정 금지 (HMAC 401 유발).
- **백엔드**: `environments/{env}/backend.tf`. `encrypt = true`, `sse_algorithm = "AES256"` 필수.
- **상태 파일**: SCP Object Storage S3 호환 엔드포인트 사용. `skip_credentials_validation = true` 필수.
- **prod 리소스**: critical 리소스에 `lifecycle { prevent_destroy = true }` 필수.
- **변수 검증**: 모듈 변수에 `validation` 블록 필수 (k8s_version, CIDR 등).
- **필수 태그**: 모든 리소스에 `environment`, `team`, `managed-by` 태그 포함.
- **K8s 버전**: `v` 접두어 포함 필수 (예: `v1.32.8`). 지원 버전은 SCP 콘솔에서 확인.
- **SCP API 주의사항**: 자주 발생하는 이슈는 `docs/provisioning-issues.md` 참조.

```hcl
# providers.tf 올바른 패턴
provider "samsungcloudplatformv2" {
  auth_url       = "https://iam.e.samsungsdscloud.com/v1"
  default_region = var.region
  # account_id = ...  ← 절대 설정 금지 (HMAC 서명 실패)
}
```

#### 주요 SCP API 허용값

| 리소스 | 잘못된 값 | 올바른 값 |
|--------|-----------|-----------|
| 서브넷 type | `PUBLIC`, `PRIVATE` | `GENERAL` |
| IGW type | `PUBLIC` | `IGW` |
| SG 프로토콜 | `ALL` | `null` / `tcp` / `udp` / `icmp` |
| 서브넷 이름 | 20자 초과 | 20자 이하 |
| `loggable = true` | 로그 스토리지 미연결 시 | `loggable = false` |

### GitOps (gitops-control-plane/, cluster-services/)

- **Argo CD 소스**: `gitlab.scp.internal` 만. GitHub 등 외부 URL 사용 금지.
- **App-of-Apps**: `gitops-control-plane/apps/app-of-apps.yaml` → ApplicationSet 3개 (infra, services, apps).
- **동기화 정책**: dev/staging 자동, prod 수동 승인.
- **Helm 차트**: `harbor.scp.internal` OCI 레지스트리에 업로드된 차트만 사용. 외부 Helm 레지스트리 금지.
- **Kustomize**: `cluster-services/` 내 각 서비스는 `kustomization.yaml` 기준 관리.

#### cluster-services 컴포넌트 및 담당 디렉토리

| 서비스 | 디렉토리 | 역할 |
|--------|----------|------|
| Argo CD | `argocd/` | GitOps 컨트롤 플레인 |
| Istio | `service-mesh/` | 서비스 메시 |
| OpenBao | `openbao/` | 시크릿 관리 (Vault 호환) |
| External Secrets | `secrets/` | OpenBao → K8s 시크릿 동기화 |
| SigNoz | `monitoring/signoz/` | 통합 모니터링·트레이싱 |
| cert-manager | `cert-manager/` | TLS 인증서 자동화 |
| CNPG | `cnpg/` | CloudNative PostgreSQL 오퍼레이터 |
| registry-mirror | `registry-mirror/` | SCP CR 미러링 DaemonSet |
| Logging | `logging/` | 로그 수집 |

### 정책 (policies/)

- **OPA**: `policies/opa/*.rego` — K8s 런타임 Webhook 대상. `opa test policies/opa/ -v`로 로컬 검증 필수.
- **Kyverno**: `policies/kyverno/*.yaml` — K8s 어드미션 컨트롤. ClusterPolicy 적용.
- **Conftest**: `policies/conftest/terraform/*.rego` — `tofu plan` JSON 출력 검증.
- **정책 ID 체계**: `SCP-SEC-*` (보안), `SCP-DS-*` (데이터 주권), `SCP-COST-*` (비용), `SCP-NET-*` (네트워킹).
- **정책 추가 시**: 반드시 `_test.rego` 단위 테스트 파일 함께 작성.

### 보안 (app-manifests/, cluster-services/)

모든 K8s 매니페스트에 아래 SecurityContext 필수:

```yaml
securityContext:
  runAsNonRoot: true
  readOnlyRootFilesystem: true
  allowPrivilegeEscalation: false
# privileged: true 절대 금지
```

이미지 레지스트리 패턴:

```yaml
# 올바른 패턴
image: harbor.scp.internal/cert-manager/cert-manager:v1.14.0

# 금지 패턴
image: docker.io/library/nginx:latest      # 외부 레지스트리 금지
image: harbor.scp.internal/app:latest      # latest 태그 금지
image: harbor.scp.internal/app:dev-latest  # floating 태그 금지
```

---

## 브랜치 및 배포 전략

| 브랜치 패턴 | 대상 환경 | 동기화 방식 |
|-------------|-----------|-------------|
| `feature/*` → `main` | dev | 자동 (PR merge 후) |
| `v*.*.*-rc.*` 태그 | staging | 자동 |
| `v*.*.*` 태그 | prod | 수동 승인 후 `argocd app sync` |

---

## 보안 검토 체크리스트

코드 변경 시 아래 항목을 반드시 확인하세요:

- [ ] SCP Provider v2(`samsungcloudplatformv2`) 사용 여부
- [ ] `providers.tf`에 `account_id` 미설정
- [ ] 자격 증명 하드코딩 없음
- [ ] 상태 파일 `encrypt = true` 설정
- [ ] 허용 리전(kr-west1, kr-east1)만 사용
- [ ] 컨테이너 이미지 출처: `harbor.scp.internal`만 사용, `latest` 태그 없음
- [ ] Pod SecurityContext 설정 완료 (`runAsNonRoot`, `readOnlyRootFilesystem`, `allowPrivilegeEscalation: false`)
- [ ] `privileged: true` 컨테이너 없음
- [ ] 필수 태그(`environment`, `team`, `managed-by`) 포함
- [ ] prod 환경 critical 리소스에 `prevent_destroy = true`
- [ ] `.env`, `*.key`, `*.pem`, `credentials*` 파일 미편집

---

## 참고 문서

| 문서 | 경로 |
|------|------|
| 프로비저닝 가이드 | `docs/PROVISIONING.md` |
| 자주 발생하는 이슈 | `docs/provisioning-issues.md` |
| 아키텍처 상세 | `docs/ARCHITECTURE.md` |
| 네트워크 설계 | `docs/NETWORK.md` |
| 보안 요구사항 | `docs/SECURITY.md` |
| 브랜치 전략 | `docs/BRANCHING.md` |
| 이미지 ID 가이드 | `docs/guides/image-id-guide.md` |
| 운영자 가이드 | `docs/operator-guide.md` |
