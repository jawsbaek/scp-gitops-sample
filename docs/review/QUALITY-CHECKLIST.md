# 품질 검수 체크리스트

> 작성일: 2026-03-10 | 최종 업데이트: 2026-03-10

---

## 목차

1. [문서 완성도 체크리스트](#1-문서-완성도-체크리스트)
2. [보안 정책 준수 체크리스트](#2-보안-정책-준수-체크리스트)
3. [IaC 코드 품질 체크리스트](#3-iac-코드-품질-체크리스트)
4. [GitOps 운영 체크리스트](#4-gitops-운영-체크리스트)
5. [CI/CD 파이프라인 체크리스트](#5-cicd-파이프라인-체크리스트)

---

## 1. 문서 완성도 체크리스트

### 1.1 핵심 문서 존재 여부

| 문서 | 경로 | 존재 여부 | 최종 업데이트 | 비고 |
|------|------|:---:|-------------|------|
| 프로비저닝 가이드 | `docs/PROVISIONING.md` | ✅ | 2026-03 | — |
| 아키텍처 문서 | `docs/ARCHITECTURE.md` | ✅ | 2026-03 | — |
| 네트워크 설계 | `docs/NETWORK.md` | ✅ | 2026-03 | — |
| 보안 정책 | `docs/SECURITY.md` | ✅ | 2026-03 | — |
| 브랜치 전략 | `docs/BRANCHING.md` | ✅ | 2026-03 | — |
| 기여 가이드 | `docs/CONTRIBUTING.md` | ✅ | 2026-03 | — |
| 운영 가이드 | `docs/operator-guide.md` | ✅ | 2026-03 | — |
| 로드맵 | `docs/ROADMAP.md` | ✅ | 2026-03 | — |
| 노드 풀 설계 | `docs/node-pool-design.md` | ✅ | 2026-03 | — |
| 프로비저닝 이슈 | `docs/provisioning-issues.md` | ✅ | 2026-03 | P-01~P-48 |
| FAQ | `docs/FAQ.md` | ✅ | 2026-03-10 | 신규 |

### 1.2 아키텍처 다이어그램 문서

| 문서 | 경로 | 존재 여부 | Mermaid 포함 |
|------|------|:---:|:---:|
| 전체 아키텍처 개요 | `docs/architecture/overview.md` | ✅ | ✅ |
| 네트워크 토폴로지 | `docs/architecture/network-topology.md` | ✅ | ✅ |
| GitOps 흐름 | `docs/architecture/gitops-flow.md` | ✅ | ✅ |
| 보안 아키텍처 | `docs/architecture/security-architecture.md` | ✅ | ✅ |
| 인시던트 대응 흐름 | `docs/architecture/incident-response-flow.md` | ✅ | ✅ |

### 1.3 리서치 문서

| 문서 | 경로 | 존재 여부 |
|------|------|:---:|
| OpenBao 버전 분석 | `docs/research/openbao-version-check.md` | ✅ |
| eBPF 모니터링 분석 | `docs/research/ebpf-dataplane-monitoring.md` | ✅ |
| Tekton/Argo Events PoC | `docs/research/tekton-argo-events-poc.md` | ✅ |
| Incident GameDay 계획 | `docs/research/incident-gameday-plan.md` | ✅ |

### 1.4 운영 문서 (Runbooks)

| 문서 | 경로 | 존재 여부 |
|------|------|:---:|
| Runbook 디렉토리 | `docs/runbooks/` | ✅ |
| 보안 요구사항 | `docs/security-requirements/` | ✅ |
| 코드 리뷰 체크리스트 | `docs/review/` | ✅ |

### 1.5 링크 유효성 (내부 참조)

| 링크 체크 항목 | 상태 |
|--------------|------|
| README.md → docs/* 링크 | ✅ |
| ARCHITECTURE.md → 세부 문서 링크 | ✅ |
| PROVISIONING.md → 단계별 문서 링크 | ✅ |
| runbooks/ 내 상호 참조 | 🔄 일부 미확인 |

---

## 2. 보안 정책 준수 체크리스트

### 2.1 자격 증명 관리

| 항목 | 기준 | 상태 |
|------|------|:---:|
| 코드에 Access Key 하드코딩 없음 | `git grep "AccessKey\|SecretKey"` 결과 없음 | ✅ |
| `.env`, `*.key`, `*.pem` 파일 미커밋 | `.gitignore` 적용 | ✅ |
| SCP 자격 증명 환경변수 사용 | `SCP_TF_ACCESS_KEY`, `SCP_TF_SECRET_KEY` | ✅ |
| DB 비밀번호 환경변수 사용 | `TF_VAR_db_admin_password` | ✅ |

### 2.2 리전 정책

| 항목 | 기준 | 상태 |
|------|------|:---:|
| 허용 리전만 사용 | `kr-west1`, `kr-east1`만 허용 | ✅ |
| 금지 리전 참조 없음 | `kr-west2`, `kr-central` 등 제거 | ✅ |
| providers.tf 리전 설정 | `default_region = "kr-west1"` | ✅ |

### 2.3 컨테이너 보안

| 항목 | 기준 | 상태 |
|------|------|:---:|
| 이미지 레지스트리 | `registry.example.com`만 허용 | ✅ |
| `latest` 태그 금지 | 명시적 버전 태그 사용 | ✅ |
| `privileged: true` 금지 | Kyverno 정책으로 enforce | ✅ |
| `runAsNonRoot: true` | 모든 Pod SecurityContext | ✅ |
| `readOnlyRootFilesystem: true` | 모든 Pod SecurityContext | ✅ |
| `allowPrivilegeEscalation: false` | 모든 Pod SecurityContext | ✅ |
| 외부 Helm 차트 금지 | 내부 미러 또는 Kustomize 사용 | ✅ |

### 2.4 네트워크 보안

| 항목 | 기준 | 상태 |
|------|------|:---:|
| IGW 방화벽 0.0.0.0/0 금지 | 관리자 IP 명시 | ✅ |
| 보안 그룹 loggable = false | 로그 스토리지 미설정 환경 | ✅ |
| Squid 프록시 화이트리스트 적용 | 허용 도메인만 외부 통신 | ✅ |
| NetworkPolicy 적용 | 네임스페이스 간 격리 | 🔄 일부 미적용 |

### 2.5 Terraform 상태 파일 보안

| 항목 | 기준 | 상태 |
|------|------|:---:|
| 백엔드 암호화 | `encrypt = true` | ✅ |
| SSE 알고리즘 | `sse_algorithm = "AES256"` | ✅ |
| 자격 증명 없이 접근 불가 | S3 백엔드 인증 필수 | ✅ |

---

## 3. IaC 코드 품질 체크리스트

### 3.1 Terraform / OpenTofu 일반

| 항목 | 기준 | 상태 |
|------|------|:---:|
| Provider 버전 고정 | `samsungcloudplatformv2 = "~> 3.1"` | ✅ |
| OpenTofu 버전 제약 | `required_version = ">= 1.8.0"` | ✅ |
| 변수명 규칙 | `snake_case` 사용 | ✅ |
| 모든 리소스 태그 포함 | `environment`, `team`, `managed-by` | ✅ |
| `prevent_destroy` 적용 | prod critical 리소스 | ✅ |
| `.terraform.lock.hcl` 커밋 | provider 버전 잠금 | ✅ |

### 3.2 SCP Provider 특이사항

| 항목 | 기준 | 상태 |
|------|------|:---:|
| 서브넷 타입 `GENERAL` 사용 | `PUBLIC`/`PRIVATE` 미사용 | ✅ |
| IGW 타입 `IGW` 사용 | `PUBLIC` 미사용 | ✅ |
| VM `state = "ACTIVE"` 설정 | 누락 시 400 오류 | ✅ |
| VM 부트볼륨 8GB 배수 | 최소 16GB | ✅ |
| 서버 타입 형식 `s1v{n}m{n}` | `s1.large` 형식 금지 | ✅ |
| `account_id` 미설정 | HMAC 방식 사용 | ✅ |

### 3.3 모듈 구조

| 항목 | 기준 | 상태 |
|------|------|:---:|
| 모듈화 적절성 | VPC, SKE, DB, Security 모듈 분리 | ✅ |
| `depends_on` 명시 | SG 모듈 → VPC 의존성 | ✅ |
| 변수 validation 적용 | CIDR, 스펙 형식 검증 | ✅ |
| 환경별 tfvars 분리 | `dev.tfvars`, `staging.tfvars`, `prod.tfvars` | ✅ |
| 민감 변수 `sensitive = true` | DB 비밀번호 등 | ✅ |

### 3.4 정책 코드 (OPA/Kyverno)

| 항목 | 기준 | 상태 |
|------|------|:---:|
| OPA 단위 테스트 존재 | `*_test.rego` 파일 | ✅ |
| Conftest 정책 적용 | region/tags/security Rego | ✅ |
| Kyverno 정책 enforce 모드 | 보안 핵심 정책 | ✅ |
| Kyverno 정책 audit 모드 | 비중요 정책 (단계적 적용) | ✅ |

---

## 4. GitOps 운영 체크리스트

### 4.1 Argo CD 설정

| 항목 | 기준 | 상태 |
|------|------|:---:|
| dev 자동 동기화 | `automated.prune: true` | ✅ |
| staging 자동 동기화 | `automated.prune: true` | ✅ |
| prod 수동 승인 | `automated` 제거 | ✅ |
| 소스 레포 GitLab 내부 | `git.example.com` 사용 | ✅ |
| 외부 GitHub URL 없음 | kustomization에서 제거됨 | ✅ |
| Health Check 설정 | 모든 앱 Health Check 정의 | 🔄 일부 누락 |

### 4.2 이미지 태그 정책

| 환경 | 태그 정책 | 상태 |
|------|---------|:---:|
| dev | `{semver}-dev.{n}` (예: 1.0.0-dev.1) | ✅ |
| staging | `{semver}-rc.{n}` (예: 1.0.0-rc.1) | ✅ |
| prod | `{semver}` (예: 1.0.0) | ✅ |
| `latest` 태그 | 모든 환경 금지 | ✅ |

### 4.3 브랜치 전략

| 항목 | 기준 | 상태 |
|------|------|:---:|
| 작업 브랜치 규칙 | `feature/*` → `main` | ✅ |
| staging 릴리스 태그 | `v*.*.*-rc.*` | ✅ |
| prod 릴리스 태그 | `v*.*.*` | ✅ |
| 직접 main 커밋 금지 | Branch Protection 적용 | 🔄 미확인 |

---

## 5. CI/CD 파이프라인 체크리스트

### 5.1 파이프라인 파일 존재 여부

| 파이프라인 | 경로 | 존재 여부 |
|-----------|------|:---:|
| Terraform 검증 | `.github/workflows/terraform-validate.yaml` | ✅ |
| 정책 검사 | `.github/workflows/policy-check.yaml` | ✅ |
| 보안 스캔 | `.github/workflows/security-scan.yaml` | ✅ |
| Drift 감지 | `.github/workflows/drift-detection.yaml` | ✅ |

### 5.2 버전 관리

| 항목 | 올바른 값 | 현재 상태 |
|------|---------|:---:|
| OpenTofu 버전 | `1.8.8` | ✅ |
| Terraform 버전 (정책용) | `1.11.0` | ✅ |
| SCP Provider 버전 | `3.1.7` | ✅ |

### 5.3 보안 스캔 항목

| 스캔 유형 | 도구 | 상태 |
|---------|------|:---:|
| IaC 취약점 스캔 | tfsec / trivy | ✅ |
| 시크릿 스캔 | gitleaks / truffleHog | ✅ |
| 컨테이너 이미지 스캔 | trivy | ✅ |
| OPA/Conftest 정책 | conftest | ✅ |

---

## 요약 현황

| 카테고리 | 완료 | 진행중 | 미완료 | 완료율 |
|---------|:---:|:---:|:---:|:---:|
| 문서 완성도 | 18 | 1 | 0 | 95% |
| 보안 정책 | 17 | 1 | 0 | 94% |
| IaC 코드 품질 | 18 | 0 | 0 | 100% |
| GitOps 운영 | 8 | 2 | 0 | 80% |
| CI/CD 파이프라인 | 10 | 0 | 0 | 100% |
| **전체** | **71** | **4** | **0** | **95%** |

> **범례**: ✅ 완료 | 🔄 진행중/부분 완료 | ❌ 미완료

---

## 관련 문서

- [docs/SECURITY.md](../SECURITY.md) — 보안 정책 전체
- [docs/CONTRIBUTING.md](../CONTRIBUTING.md) — 기여 가이드 및 코딩 컨벤션
- [docs/review/](.) — 코드 리뷰 체크리스트 모음
