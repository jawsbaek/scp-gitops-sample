# SOC 2 Type II Trust Services Criteria 매핑

> AICPA SOC 2 Type II 신뢰 서비스 기준과 SCP GitOps 인프라 구현의 매핑입니다.
> 최종 갱신: 2026-03-09

## 적용 Trust Services Criteria

- [x] CC (공통 기준 / Common Criteria) — 보안
- [x] A (Availability) — 가용성
- [x] C (Confidentiality) — 기밀성
- [x] PI (Processing Integrity) — 처리 무결성
- [ ] P (Privacy) — 프라이버시 (PIPA 문서에서 별도 관리)

---

## CC — 공통 기준 (Common Criteria / Security)

### CC1 통제 환경 (Control Environment)

| 기준 | 설명 | 구현 방법 | 관련 파일 | 상태 |
|------|------|-----------|-----------|------|
| CC1.1 | COSO 원칙에 따른 무결성·윤리 | 보안 정책(CLAUDE.md) 전팀 공유, 코드 리뷰 필수 | `CLAUDE.md`, `docs/SECURITY.md` | 구현됨 |
| CC1.2 | 이사회 보안 감독 | 플랫폼팀 승인자 지정, prod 배포 수동 승인 | Argo CD prod 설정 | 구현됨 |
| CC1.3 | 조직 구조·권한 | RBAC 역할 분리 (개발자/운영자/관리자) | `docs/security-requirements/access-control/rbac-matrix.md` | 구현됨 |
| CC1.4 | 인재 채용·역량 | 공급망 보안 정책 문서, Provider 도입 절차 | `docs/security-requirements/supply-chain/` | 구현됨 |
| CC1.5 | 책임 부여 | GitLab PR 작성자·승인자 기록, Argo CD 배포 이력 | GitLab, Argo CD 감사 로그 | 구현됨 |

### CC2 소통 및 정보 (Communication and Information)

| 기준 | 설명 | 구현 방법 | 관련 파일 | 상태 |
|------|------|-----------|-----------|------|
| CC2.1 | 내부 통제 정보 제공 | SECURITY.md, 규정 준수 문서 저장소 관리 | `docs/security-requirements/` | 구현됨 |
| CC2.2 | 내부 소통 | GitLab 이슈·PR 코멘트, Argo CD 알림 채널 | GitLab, Argo CD | 구현됨 |
| CC2.3 | 외부 소통 | SCP 서비스 공지 구독, Provider SDK 만료 경보 | `docs/security-requirements/supply-chain/terraform-provider-policy.md` | 구현됨 |

### CC3 위험 평가 (Risk Assessment)

| 기준 | 설명 | 구현 방법 | 관련 파일 | 상태 |
|------|------|-----------|-----------|------|
| CC3.1 | 목표 명세 | IaC 설계 목표, 보안 요구사항 문서화 | `docs/security-requirements/` | 구현됨 |
| CC3.2 | 위험 식별·분석 | 위협 모델링 문서, OPA 정책 자동 검증 | `docs/security-requirements/threat-models/` | 부분 구현 |
| CC3.3 | 사기 위험 | 자격 증명 하드코딩 금지, PR 리뷰 필수 | `CLAUDE.md` 절대 금지 항목 | 구현됨 |
| CC3.4 | 변경 식별 | GitOps 드리프트 감지(평일 KST 09:00), IaC 변경 PR | `.github/workflows/drift-detect.yaml` | 구현됨 |

### CC4 모니터링 활동 (Monitoring Activities)

| 기준 | 설명 | 구현 방법 | 관련 파일 | 상태 |
|------|------|-----------|-----------|------|
| CC4.1 | 통제 평가 수행 | 분기별 컴플라이언스 점검, OPA/Conftest 자동 테스트 | `docs/security-requirements/audit/checklist-quarterly.md` | 구현됨 |
| CC4.2 | 부족점 평가·전달 | GitLab 이슈 트래킹, 보안 취약점 PR 기록 | GitLab 이슈 | 구현됨 |

### CC5 통제 활동 (Control Activities)

| 기준 | 설명 | 구현 방법 | 관련 파일 | 상태 |
|------|------|-----------|-----------|------|
| CC5.1 | 위험 대응 통제 선택 | Kyverno enforce 정책, OPA deny 규칙 | `policies/kyverno/`, `policies/opa/` | 구현됨 |
| CC5.2 | 기술 통제 설계 | IaC 100% 코드화, GitOps 자동화 | `environments/`, `modules/` | 구현됨 |
| CC5.3 | 정책·절차 배포 | CLAUDE.md, SECURITY.md 저장소 관리 | `CLAUDE.md`, `docs/SECURITY.md` | 구현됨 |

### CC6 논리·물리 접근 통제 (Logical and Physical Access)

| 기준 | 설명 | 구현 방법 | 관련 파일 | 상태 |
|------|------|-----------|-----------|------|
| CC6.1 | 논리 접근 통제 | SCP IAM + MFA, Argo CD RBAC, GitLab Protected Branch | `cluster-services/argocd/` | 구현됨 |
| CC6.2 | 사용자 등록·해제 | SCP IAM 사용자 관리, 퇴사자 접근 즉시 회수 절차 | 조직 운영 정책 | 구현됨 |
| CC6.3 | 접근 권한 검토 | 분기별 접근 권한 검토 (`checklist-quarterly.md` 포함) | `docs/security-requirements/audit/` | 구현됨 |
| CC6.4 | 물리적 접근 제한 | SCP 데이터센터 물리 보안 (SCP 책임) | SCP 서비스 약관 | 위임됨 |
| CC6.6 | 외부 위협 대응 | Security Group CIDR 제한, NetworkPolicy 격리 | `modules/security/main.tf` | 구현됨 |
| CC6.7 | 이동 미디어 | 외부 레지스트리·Provider 금지, 내부 Harbor 전용 | `policies/kyverno/restrict-registries.yaml` | 구현됨 |
| CC6.8 | 악성 소프트웨어 방지 | 이미지 서명 검증, 승인된 Provider만 허용 | `docs/security-requirements/supply-chain/` | 구현됨 |

### CC7 시스템 운영 (System Operations)

| 기준 | 설명 | 구현 방법 | 관련 파일 | 상태 |
|------|------|-----------|-----------|------|
| CC7.1 | 취약성 감지 | checkov, tfsec CI 자동 실행, OPA 단위 테스트 31개 | `policies/opa/*_test.rego`, CI/CD | 구현됨 |
| CC7.2 | 이상 감지 | SigNoz 통합 모니터링, SCP CloudTrail 이상 탐지 | `cluster-services/monitoring/signoz/` | 구현됨 |
| CC7.3 | 사고 평가 | 사고 대응 절차, Argo CD 알림 → 담당자 에스컬레이션 | `docs/security-requirements/incident-response/` | 부분 구현 |
| CC7.4 | 사고 대응 | 롤백 절차(Argo CD Sync 이전 버전), IaC 상태 복구 | Argo CD, OpenTofu 상태 백업 | 구현됨 |
| CC7.5 | 식별된 결함 복구 | GitOps 자동 드리프트 수정, PR 기반 수정 | `.github/workflows/drift-detect.yaml` | 구현됨 |

### CC8 변경 관리 (Change Management)

| 기준 | 설명 | 구현 방법 | 관련 파일 | 상태 |
|------|------|-----------|-----------|------|
| CC8.1 | 인프라 변경 | PR 리뷰 필수, Argo CD 동기화 이력, IaC 버전 관리 | GitLab, Argo CD | 구현됨 |

### CC9 위험 완화 (Risk Mitigation)

| 기준 | 설명 | 구현 방법 | 관련 파일 | 상태 |
|------|------|-----------|-----------|------|
| CC9.1 | 비즈니스 중단 위험 | 다중 리전(kr-west1/kr-east1) HA, 자동 복구 GitOps | `environments/prod/` | 구현됨 |
| CC9.2 | 벤더 위험 관리 | Provider 승인 정책, SCP SDK 만료 추적 | `docs/security-requirements/supply-chain/terraform-provider-policy.md` | 구현됨 |

---

## A — 가용성 (Availability)

| 기준 | 설명 | 구현 방법 | 관련 파일 | 상태 |
|------|------|-----------|-----------|------|
| A1.1 | 가용성 목표 및 정책 | prod 환경 다중 리전 HA, SLA 정의 | `environments/prod/` | 구현됨 |
| A1.2 | 가용성 모니터링 | SigNoz 업타임 모니터링, SCP CloudTrail 가용성 알림 | `cluster-services/monitoring/signoz/` | 구현됨 |
| A1.3 | 복구 절차 | GitOps 자동 복구(Argo CD), Terraform 상태 복구 절차 | Argo CD, `environments/*/backend.tf` | 구현됨 |

---

## C — 기밀성 (Confidentiality)

| 기준 | 설명 | 구현 방법 | 관련 파일 | 상태 |
|------|------|-----------|-----------|------|
| C1.1 | 기밀 정보 식별 | 비밀(자격 증명, 키) 분류 및 OpenBao 관리 | `cluster-services/openbao/` | 구현됨 |
| C1.2 | 기밀 정보 폐기 | OpenBao 비밀 순환(rotation), SCP KMS 키 폐기 절차 | `cluster-services/openbao/`, SCP KMS | 부분 구현 |

---

## PI — 처리 무결성 (Processing Integrity)

| 기준 | 설명 | 구현 방법 | 관련 파일 | 상태 |
|------|------|-----------|-----------|------|
| PI1.1 | 처리 완료·정확성 | Argo CD Sync 상태 검증, tofu plan → apply 이중 확인 | Argo CD, CI/CD | 구현됨 |
| PI1.2 | 처리 권한 | prod 배포 수동 승인, PR 리뷰 2인 이상 | Argo CD, GitLab 설정 | 구현됨 |
| PI1.3 | 처리 무결성 보장 | `.terraform.lock.hcl` 체크섬 검증, 이미지 태그 고정 | `environments/.terraform.lock.hcl` | 구현됨 |
| PI1.4 | 처리 오류 감지 | CI/CD 실패 알림, OPA 정책 위반 자동 차단 | CI/CD 파이프라인, `policies/opa/` | 구현됨 |
| PI1.5 | 처리 산출물 배포 | 특정 이미지 태그 고정 배포, GitOps 이력 보존 | `app-manifests/`, Argo CD | 구현됨 |

---

## 연속성 테스트 일정

### DR(재해 복구) 테스트

| 테스트 유형 | 주기 | 시나리오 | 담당 | 최근 실행 |
|-------------|------|----------|------|-----------|
| GitOps 롤백 테스트 | 분기 1회 | Argo CD 이전 버전 강제 동기화 | 플랫폼팀 | — |
| Terraform 상태 복구 | 반기 1회 | S3 백업에서 tfstate 복원 후 plan 검증 | 플랫폼팀 | — |
| 리전 장애 대응 훈련 | 연 1회 | kr-west1 장애 시 kr-east1 절체 시뮬레이션 | 플랫폼팀 + 운영팀 | — |
| 비밀 유출 대응 훈련 | 반기 1회 | OpenBao 비밀 전체 순환, SCP 자격 증명 교체 | 보안팀 | — |

### 가용성 SLO 목표

| 환경 | 목표 업타임 | 허용 다운타임(월) | HA 구성 |
|------|-------------|-------------------|---------|
| prod | 99.9% | 43.8분 | kr-west1 + kr-east1 다중 리전 |
| staging | 99.5% | 3.6시간 | kr-west1 단일 리전 |
| dev | 99.0% | 7.3시간 | kr-west1 단일 리전 |

### SOC 2 감사 증적 수집 항목

| 증적 유형 | 수집 방법 | 보존 기간 |
|-----------|-----------|-----------|
| Argo CD 배포 이력 | Argo CD UI Export / API | 1년 |
| GitLab PR 승인 기록 | GitLab API 추출 | 1년 |
| OPA/Conftest 정책 테스트 결과 | CI/CD 로그 아카이브 | 1년 |
| SCP CloudTrail API 로그 | SCP Object Storage 보존 | 1년 |
| Kyverno 정책 위반 이벤트 | Kubernetes 이벤트 로그 | 6개월 |
| 드리프트 감지 실행 결과 | GitHub Actions 로그 | 90일 |

---

## 관련 문서

- [ISO 27001 매핑](./iso27001.md) — 기술적 통제 세부 항목
- [PIPA 매핑](./pipa.md) — Privacy TSC 관련 개인정보 처리
- [분기별 감사 체크리스트](../audit/checklist-quarterly.md)
- [공급망 보안](../supply-chain/terraform-provider-policy.md)
- [SECURITY.md](../../SECURITY.md)
