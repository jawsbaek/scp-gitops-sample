# 개인정보 보호법 (PIPA) 요구사항 매핑

> 개인정보 보호법(Personal Information Protection Act) 요구사항과 SCP GitOps 인프라 구현의 매핑입니다.
> 최종 갱신: 2026-03-09

## 적용 범위

이 문서는 SCP GitOps 인프라가 처리하거나 저장할 수 있는 개인정보에 대한 PIPA 준수 요구사항을 정의합니다.

**본 프로젝트가 다루는 개인정보 유형:**
- 인프라 운영자 계정 정보 (SCP IAM, GitLab 계정)
- CI/CD 파이프라인 실행 로그 (사용자 ID, IP 주소 포함 가능)
- Argo CD 감사 로그 (배포 수행자 정보)
- SCP CloudTrail 로그 (API 호출자 정보)

---

## 요구사항 매핑

### 수집·이용 원칙 (제15조~제22조)

| PIPA 조항 | 요구사항 | 구현 방법 | 담당 컴포넌트 | 상태 |
|-----------|----------|-----------|---------------|------|
| 제15조 | 개인정보 수집·이용 목적 제한 | 인프라 운영 목적에 한정, 불필요 개인정보 수집 금지 | IaC 설계 원칙 | 구현됨 |
| 제16조 | 수집하는 개인정보 항목 최소화 | 운영에 필요한 최소 항목만 로그 수집 (IP, 사용자 ID) | `cluster-services/monitoring/` | 구현됨 |
| 제17조 | 개인정보 제3자 제공 금지 | 외부 클라우드·레지스트리 전송 금지 정책 적용 | `policies/conftest/terraform/region.rego` | 구현됨 |
| 제22조 | 동의 방법 | 인프라 운영자 동의 절차 (SCP 계정 가입 시 처리) | SCP 플랫폼 처리 | 위임됨 |

### 안전조치 의무 (제29조)

| PIPA 조항 | 요구사항 | 구현 방법 | 담당 컴포넌트 | 상태 |
|-----------|----------|-----------|---------------|------|
| 제29조 ①항 | 내부 관리계획 수립 | SECURITY.md, CLAUDE.md 보안 정책 문서화 | `docs/SECURITY.md` | 구현됨 |
| 제29조 ①항 | 접근 통제 | RBAC, Argo CD 역할 분리, prod 수동 승인 | `cluster-services/argocd/`, `policies/kyverno/` | 구현됨 |
| 제29조 ①항 | 접근 기록 보관 | SCP CloudTrail, Argo CD 감사 로그 최소 6개월 보존 | `cluster-services/monitoring/` | 구현됨 |
| 제29조 ①항 | 암호화 | SCP KMS AES-256, TLS 1.2+, OpenBao 비밀 암호화 | `cluster-services/openbao/`, `environments/*/backend.tf` | 구현됨 |
| 제29조 ①항 | 보안 프로그램 설치 | checkov, tfsec, OPA/Conftest 자동 스캔 | CI/CD 파이프라인 | 구현됨 |
| 제29조 ①항 | 물리적 접근 통제 | SCP 데이터센터 물리 보안 (SCP 책임 영역) | SCP 서비스 약관 | 위임됨 |

### 개인정보처리자 의무 (제30조~제34조)

| PIPA 조항 | 요구사항 | 구현 방법 | 담당 컴포넌트 | 상태 |
|-----------|----------|-----------|---------------|------|
| 제30조 | 개인정보 처리방침 공개 | 인프라 운영 정책 문서화 및 저장소 공개 | `docs/SECURITY.md` | 구현됨 |
| 제31조 | 개인정보 보호책임자 지정 | 플랫폼팀 보안 담당자 지정 | 조직 운영 정책 | 구현됨 |
| 제32조 | 개인정보 파일 등록 | 처리 시스템별 개인정보 파일 목록 관리 | 내부 대장 | 부분 구현 |
| 제34조 | 개인정보 유출 통지 | 사고 대응 절차에 유출 통지 프로세스 포함 | `docs/security-requirements/incident-response/` | 부분 구현 |

### 개인정보 국외 이전 금지 (제28조의8)

| PIPA 조항 | 요구사항 | 구현 방법 | 담당 컴포넌트 | 상태 |
|-----------|----------|-----------|---------------|------|
| 제28조의8 | 국외 이전 제한 | OPA data-sovereignty.rego — kr-west1/kr-east1 이외 리전 차단 | `policies/opa/data-sovereignty.rego` | 구현됨 |
| 제28조의8 | 국외 이전 제한 | Conftest region.rego — Terraform plan 단계 리전 검증 | `policies/conftest/terraform/region.rego` | 구현됨 |
| 제28조의8 | 국외 이전 제한 | 외부 클라우드 프로바이더 리소스 생성 금지 | `CLAUDE.md` 절대 금지 항목 | 구현됨 |

---

## SCP 환경에서의 개인정보 처리 제한 정책

### 1. 데이터 주권 (Sovereign Cloud) 요구사항

SCP GitOps 인프라는 삼성SDS Sovereign Cloud 정책에 따라 모든 데이터를 한국 리전에 저장합니다.

```
허용 리전: kr-west1 (판교), kr-east1 (춘천)
금지 리전: 모든 해외 리전, kr-west2/kr-central 등 SCP v2 미제공 리전
```

**자동 검증 메커니즘:**

```rego
# policies/opa/data-sovereignty.rego
# policies/conftest/terraform/region.rego
deny[msg] {
  allowed_regions := {"kr-west1", "kr-east1"}
  region := input.resource_changes[_].change.after.region
  not allowed_regions[region]
  msg := sprintf("금지된 리전 사용: %s (허용: kr-west1, kr-east1)", [region])
}
```

### 2. 개인정보 처리 최소화 원칙

| 처리 단계 | 정책 | 구현 |
|-----------|------|------|
| 수집 | 운영 목적 필요 최소 항목만 로그 기록 | 모니터링 설정에서 PII 필드 제외 |
| 저장 | AES-256 암호화 상태 저장 | `backend.tf` `encrypt = true`, `sse_algorithm = "AES256"` |
| 이용 | 인프라 운영 목적으로만 접근 | RBAC, Argo CD 역할 제한 |
| 파기 | 보존 기간 경과 시 자동 삭제 | SCP Object Storage 수명주기 정책 |
| 이전 | 국내 한국 리전 내에서만 처리 | OPA/Conftest 정책 자동 차단 |

### 3. 접근 로그 보존 정책

| 로그 유형 | 보존 기간 | 저장 위치 | 암호화 |
|-----------|-----------|-----------|--------|
| SCP CloudTrail API 로그 | 1년 | SCP Object Storage (kr-west1) | AES-256 |
| Argo CD 감사 로그 | 6개월 | SCP Object Storage (kr-west1) | AES-256 |
| GitLab CI/CD 실행 로그 | 6개월 | git.example.com | TLS + 저장 암호화 |
| Kubernetes 이벤트 로그 | 3개월 | SigNoz (클러스터 내) | TLS |

### 4. 민감 정보 처리 금지 사항

IaC 코드 및 GitOps 파이프라인에서 다음 처리를 금지합니다:

```
- 자격 증명(access_key, secret_key, password) 코드 하드코딩
- 개인식별정보(주민등록번호, 여권번호 등) 로그 출력
- 비밀(secret) 값을 ConfigMap/환경변수에 평문 저장
- .env, *.key, *.pem, credentials* 파일 Git 커밋
```

**OpenBao(Vault)를 통한 비밀 관리:**

```yaml
# 비밀은 반드시 OpenBao에서 동적으로 주입
# cluster-services/openbao/ 참조
env:
  - name: DB_PASSWORD
    valueFrom:
      secretKeyRef:
        name: db-credentials  # OpenBao Injector가 주입
        key: password
```

---

## 데이터 주권 요구사항 매핑

### OPA 정책과 PIPA 조항 대응표

| OPA/Conftest 정책 파일 | PIPA 조항 | 통제 내용 |
|------------------------|-----------|-----------|
| `policies/opa/data-sovereignty.rego` | 제28조의8 (국외이전 제한) | Kubernetes 리소스의 리전 라벨 검증 |
| `policies/conftest/terraform/region.rego` | 제28조의8 (국외이전 제한) | Terraform plan 단계 리전 자동 차단 |
| `policies/opa/security.rego` | 제29조 (안전조치) | 권한 상승 컨테이너, 루트 실행 금지 |
| `policies/kyverno/restrict-registries.yaml` | 제29조 (안전조치) | 미인가 이미지 레지스트리 차단 |

### 연간 PIPA 준수 점검 일정

| 시기 | 점검 항목 | 담당 |
|------|-----------|------|
| 매 분기 | OPA/Conftest 정책 적용 현황 점검 | 플랫폼팀 |
| 매 분기 | 접근 로그 보존 여부 확인 | 보안팀 |
| 연 1회 | 개인정보 파일 목록 갱신 | 개인정보보호책임자 |
| 연 1회 | 위탁사(SCP) 보안 감사 확인서 수령 | 보안팀 |
| 법 개정 시 | 이 문서 및 관련 정책 업데이트 | 플랫폼팀 |

---

## 관련 문서

- [데이터 주권 정책](../../SECURITY.md#2-데이터-주권-정책)
- [OPA 데이터 주권 정책](../../../policies/opa/data-sovereignty.rego)
- [Conftest 리전 정책](../../../policies/conftest/terraform/region.rego)
- [ISO 27001 매핑](./iso27001.md) — A.8.11(데이터 마스킹), A.5.23(클라우드 서비스)
- [분기별 감사 체크리스트](../audit/checklist-quarterly.md)
