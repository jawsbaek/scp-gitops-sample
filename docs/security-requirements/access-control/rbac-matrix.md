# RBAC 접근 권한 매트릭스

> 팀·역할별 Argo CD / Terraform(OpenTofu) / SKE 클러스터 / SCP 콘솔 / Vault 접근 권한 정의입니다.
> 최종 수정: 2026-03-09 | 관리 책임자: platform-admin

---

## 역할 정의

| 역할 | 설명 | 담당 팀 | 인증 방식 |
|------|------|---------|----------|
| `platform-admin` | 플랫폼 전체 관리자 — 모든 환경 전권 | 플랫폼팀 | SSO + MFA (TOTP) |
| `dev-engineer` | 개발 환경 전담 엔지니어 | 개발팀 | SSO + MFA |
| `staging-engineer` | 스테이징 환경 전담 엔지니어 | QA/릴리스팀 | SSO + MFA |
| `prod-engineer` | 프로덕션 읽기 전용 + 배포 승인자 | SRE팀 | SSO + MFA (하드웨어 키 권장) |
| `security-reviewer` | 보안팀 감사자 — 전 환경 읽기 전용 | 보안팀 | SSO + MFA |
| `dba` | 데이터베이스 전담 관리자 | DBA팀 | SSO + MFA |
| `ci-cd-bot` | GitLab CI/GitHub Actions 서비스 계정 | 자동화 | OIDC 토큰 (키 없음) |
| `argo-image-updater` | 이미지 태그 자동 갱신 봇 | 자동화 | ServiceAccount 토큰 |
| `readonly-auditor` | 외부 감사인 — 일시적 읽기 전용 | 외부 | SSO (기간 한정) |

---

## Argo CD 권한 매트릭스

> Argo CD RBAC은 `argocd-rbac-cm` ConfigMap의 `policy.csv`로 관리합니다.
> 파일: `cluster-services/argocd/argocd-rbac-cm.yaml`

| 역할 | dev 앱 조회 | dev 앱 동기화 | staging 앱 조회 | staging 앱 동기화 | prod 앱 조회 | prod 배포 승인 | 글로벌 설정 변경 | 프로젝트 관리 |
|------|:-----------:|:-------------:|:---------------:|:-----------------:|:------------:|:--------------:|:----------------:|:-------------:|
| `platform-admin` | O | O | O | O | O | O | O | O |
| `dev-engineer` | O | O | O | X | X | X | X | X |
| `staging-engineer` | O | X | O | O | X | X | X | X |
| `prod-engineer` | O | X | O | X | O | O (수동) | X | X |
| `security-reviewer` | O | X | O | X | O | X | X | X |
| `dba` | X | X | X | X | O (DB 앱만) | X | X | X |
| `ci-cd-bot` | O | O | O | O | O | X | X | X |
| `argo-image-updater` | X | X (이미지만) | X | X (이미지만) | X | X | X | X |
| `readonly-auditor` | O | X | O | X | O | X | X | X |

### Argo CD policy.csv 예시

```csv
# platform-admin: 전체 권한
p, role:platform-admin, applications, *, */*, allow
p, role:platform-admin, clusters, *, *, allow
p, role:platform-admin, repositories, *, *, allow
p, role:platform-admin, projects, *, *, allow

# dev-engineer: dev 앱 동기화 + staging 읽기
p, role:dev-engineer, applications, get, dev/*, allow
p, role:dev-engineer, applications, sync, dev/*, allow
p, role:dev-engineer, applications, get, staging/*, allow

# staging-engineer: staging 동기화
p, role:staging-engineer, applications, get, */*, allow
p, role:staging-engineer, applications, sync, staging/*, allow

# prod-engineer: prod 읽기 + 수동 동기화 (승인 후)
p, role:prod-engineer, applications, get, */*, allow
p, role:prod-engineer, applications, sync, prod/*, allow
p, role:prod-engineer, applications, action/*, prod/*, allow

# security-reviewer: 전체 읽기 전용
p, role:security-reviewer, applications, get, */*, allow
p, role:security-reviewer, clusters, get, *, allow
p, role:security-reviewer, repositories, get, *, allow

# ci-cd-bot: dev/staging 동기화 (prod 제외)
p, role:ci-cd-bot, applications, get, */*, allow
p, role:ci-cd-bot, applications, sync, dev/*, allow
p, role:ci-cd-bot, applications, sync, staging/*, allow
p, role:ci-cd-bot, applications, create, */*, allow
p, role:ci-cd-bot, applications, update, dev/*, allow
p, role:ci-cd-bot, applications, update, staging/*, allow

# 그룹 바인딩 (SSO 연동)
g, scp-platform-admins, role:platform-admin
g, scp-dev-engineers, role:dev-engineer
g, scp-staging-engineers, role:staging-engineer
g, scp-prod-engineers, role:prod-engineer
g, scp-security-team, role:security-reviewer
```

---

## Terraform(OpenTofu) 실행 권한 매트릭스

> CI/CD 봇은 OIDC를 통해 단기 자격 증명만 발급받아 사용합니다.
> 직접 `tofu apply`는 MR 승인 후 파이프라인에서만 실행됩니다.

| 역할 | dev plan | dev apply | staging plan | staging apply | prod plan | prod apply | 상태 파일 직접 접근 |
|------|:--------:|:---------:|:------------:|:-------------:|:---------:|:----------:|:------------------:|
| `platform-admin` | O | O | O | O | O | O | O |
| `dev-engineer` | O | O | O | X | X | X | X |
| `staging-engineer` | O | X | O | X | X | X | X |
| `prod-engineer` | O | X | O | X | O | X (승인만) | X |
| `security-reviewer` | X | X | X | X | X | X | O (읽기) |
| `ci-cd-bot` | O | O (dev) | O | O (staging) | O | O (승인 후) | X |

### 환경별 보호 규칙

| 환경 | apply 조건 | 승인자 수 | 대기 시간 |
|------|-----------|----------|---------|
| dev | MR 머지 후 자동 | 1명 이상 | 없음 |
| staging | MR 머지 후 자동 | 2명 이상 | 없음 |
| prod | 수동 파이프라인 트리거 | `platform-admin` + `prod-engineer` 2명 | 24시간 검토 |

---

## Kubernetes (SKE) RBAC 매트릭스

> ServiceAccount와 ClusterRole은 `cluster-services/` 하위 각 컴포넌트 디렉토리에서 관리합니다.

| 역할 | dev 네임스페이스 | staging 네임스페이스 | prod 네임스페이스 | 클러스터 리소스 (노드 등) | 시크릿 읽기 | 시크릿 쓰기 |
|------|:--------------:|:------------------:|:---------------:|:------------------------:|:-----------:|:-----------:|
| `platform-admin` | 전체 | 전체 | 전체 | 전체 | O | O |
| `dev-engineer` | 전체 | 읽기 | X | X | dev만 | X |
| `staging-engineer` | 읽기 | 전체 | X | X | staging만 | X |
| `prod-engineer` | X | 읽기 | 읽기 | 읽기 | X | X |
| `security-reviewer` | 읽기 | 읽기 | 읽기 | 읽기 | X | X |
| `dba` | X | X | db 네임스페이스만 | X | X | X |
| `ci-cd-bot` | 배포 전용 | 배포 전용 | X | X | X | X |

### ClusterRole 바인딩 예시

```yaml
# prod-engineer: prod 네임스페이스 읽기 전용
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: prod-engineer-readonly
  namespace: prod-apps
subjects:
  - kind: Group
    name: scp-prod-engineers   # SSO 그룹 연동
    apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: ClusterRole
  name: view
  apiGroup: rbac.authorization.k8s.io
---
# ci-cd-bot: dev/staging 배포 전용 ServiceAccount
apiVersion: v1
kind: ServiceAccount
metadata:
  name: ci-cd-bot
  namespace: argocd
  annotations:
    scp.skcc.com/managed-by: "gitops"
    scp.skcc.com/owner: "platform-team"
```

---

## SCP 콘솔 / API 접근 권한 매트릭스

> SCP IAM 정책은 `environments/{env}/iam.tf`에서 관리합니다.
> SCP Provider v2 권한 체계를 따릅니다.

| 역할 | SCP 콘솔 로그인 | VPC/네트워크 관리 | SKE 클러스터 관리 | Object Storage 접근 | DBaaS 관리 | IAM 관리 | 청구/비용 조회 |
|------|:--------------:|:-----------------:|:-----------------:|:-------------------:|:----------:|:--------:|:--------------:|
| `platform-admin` | O | O | O | O | O | O | O |
| `dev-engineer` | O (dev) | X | O (dev) | O (dev 버킷만) | O (dev) | X | X |
| `staging-engineer` | O (staging) | X | O (staging) | O (staging 버킷만) | O (staging) | X | X |
| `prod-engineer` | O (prod) | X | 읽기 | 읽기 | 읽기 | X | O |
| `security-reviewer` | O (읽기) | 읽기 | 읽기 | 읽기 (감사 로그) | X | 읽기 | O |
| `dba` | O (DB만) | X | X | X | O | X | X |
| `ci-cd-bot` | X (API만) | X | O (배포 전용) | O (상태 파일 버킷) | X | X | X |

### SCP Object Storage 버킷 접근 정책

| 버킷 | 읽기 허용 | 쓰기 허용 | 설명 |
|------|---------|---------|------|
| `scp-tfstate-dev` | platform-admin, ci-cd-bot, dev-engineer | platform-admin, ci-cd-bot | dev Terraform 상태 파일 |
| `scp-tfstate-staging` | platform-admin, ci-cd-bot, staging-engineer | platform-admin, ci-cd-bot | staging 상태 파일 |
| `scp-tfstate-prod` | platform-admin, ci-cd-bot, prod-engineer, security-reviewer | platform-admin (수동만) | prod 상태 파일 (암호화 필수) |
| `scp-audit-logs` | platform-admin, security-reviewer | 자동화 시스템만 | 감사 로그 (불변 설정) |
| `scp-security-evidence` | platform-admin, security-reviewer | ci-cd-bot (증거 업로드) | 컴플라이언스 증거 |

---

## Vault (OpenBao) 시크릿 접근 매트릭스

> Vault 정책 파일: `cluster-services/openbao/`
> Kubernetes Auth Method로 ServiceAccount 기반 인증을 사용합니다.

| 역할 | dev 시크릿 경로 | staging 시크릿 경로 | prod 시크릿 경로 | Vault 정책 관리 | PKI 인증서 발급 |
|------|:--------------:|:------------------:|:---------------:|:--------------:|:--------------:|
| `platform-admin` | 전체 | 전체 | 전체 | O | O |
| `dev-engineer` | 읽기/쓰기 | 읽기 | X | X | dev만 |
| `staging-engineer` | 읽기 | 읽기/쓰기 | X | X | staging만 |
| `prod-engineer` | X | 읽기 | 읽기 | X | X |
| `security-reviewer` | 메타데이터만 | 메타데이터만 | 메타데이터만 | X | X |
| `ci-cd-bot` (K8s SA) | 해당 앱만 | 해당 앱만 | 해당 앱만 | X | X |

### Vault 경로 구조

```
secret/
  scp-gitops/
    dev/
      database/         # dev DB 자격증명
      app-configs/      # 앱 설정 시크릿
    staging/
      database/
      app-configs/
    prod/
      database/         # prod-engineer 읽기 불가 (앱 SA만 접근)
      app-configs/
pki/
  scp-internal-ca/      # 내부 TLS 인증서 발급
```

---

## GitLab 저장소 접근 권한

| 역할 | 코드 읽기 | MR 생성 | MR 승인 | main 직접 푸시 | 파이프라인 실행 | 환경 변수 관리 |
|------|:--------:|:-------:|:-------:|:--------------:|:--------------:|:--------------:|
| `platform-admin` | O | O | O | O (긴급시) | O | O |
| `dev-engineer` | O | O | X | X | O (dev) | X |
| `staging-engineer` | O | O | O (staging MR) | X | O (staging) | X |
| `prod-engineer` | O | O | O (prod MR) | X | O (prod, 수동) | X |
| `security-reviewer` | O | X | O (보안 검토) | X | X | X |
| `ci-cd-bot` | O | O (자동) | X | X | O | X |

---

## 권한 검토 및 갱신 주기

| 검토 항목 | 주기 | 담당자 | 관련 문서 |
|----------|------|-------|---------|
| 역할 멤버십 검토 | 분기별 | platform-admin | `docs/security-requirements/audit/checklist-quarterly.md` |
| 서비스 계정 토큰 로테이션 | 90일 | ci-cd-bot 자동 | Vault 동적 시크릿 정책 |
| prod-engineer 접근 권한 | 반기별 | security-reviewer | 접근 로그 감사 |
| 외부 감사인 계정 | 감사 종료 즉시 | platform-admin | 임시 계정 만료 정책 |
| SCP IAM 정책 | 분기별 | platform-admin | `environments/*/iam.tf` |

---

## 관련 파일

| 파일 | 설명 |
|------|------|
| `policies/kyverno/require-run-as-nonroot.yaml` | K8s 런타임 보안 정책 |
| `policies/opa/security.rego` | OPA Gatekeeper 접근 통제 정책 |
| `cluster-services/argocd/` | Argo CD RBAC 설정 |
| `cluster-services/openbao/` | Vault/OpenBao 정책 |
| `environments/*/iam.tf` | SCP IAM 역할 정의 |
| `docs/security-requirements/audit/checklist-quarterly.md` | 분기별 접근 권한 감사 체크리스트 |
