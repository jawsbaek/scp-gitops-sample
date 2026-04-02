# 클라우드 보안 인증제 (CSAP) 요구사항 매핑

> 과학기술정보통신부 클라우드 보안 인증제(Cloud Security Assurance Program) 요구사항과
> SCP GitOps 인프라의 기술 구현 매핑입니다.
> 최종 수정: 2026-03-09 | 인증 목표 등급: 표준 등급

---

## 인증 등급

- [x] 표준 등급 (공공기관 민감도 낮은 업무, SaaS/IaaS)
- [ ] 고급 등급 (국가안보·개인정보 고도 민감 업무 — 별도 검토 필요)

---

## 1. 접근 통제 (AC)

| CSAP 통제 항목 | 항목 번호 | 기술 구현 (Technical Control) | 구현 파일 | 상태 |
|---------------|---------|------------------------------|---------|------|
| 사용자 계정 관리 | AC-01 | SSO + MFA 필수화, 역할 기반 계정 분리 | `docs/security-requirements/access-control/rbac-matrix.md` | 구현 완료 |
| 접근 권한 최소화 | AC-02 | Argo CD policy.csv, K8s RBAC ClusterRole 최소 권한 | `cluster-services/argocd/argocd-rbac-cm.yaml` | 구현 완료 |
| 특권 계정 관리 | AC-03 | platform-admin 하드웨어 키 MFA, 감사 로그 연동 | `policies/opa/security.rego` | 구현 완료 |
| 계정 잠금 정책 | AC-04 | SCP IAM 5회 실패 시 잠금, GitLab 계정 잠금 | SCP 콘솔 IAM 설정 | 구현 완료 |
| 세션 타임아웃 | AC-05 | Argo CD 세션 8시간, Vault 토큰 TTL 1시간 | `cluster-services/argocd/argocd-cm.yaml` | 구현 완료 |
| 접근 권한 정기 검토 | AC-06 | 분기별 RBAC 검토 체크리스트 | `docs/security-requirements/audit/checklist-quarterly.md` | 절차 수립 |
| 외부 접근 통제 | AC-07 | SCP Security Group — 허용 CIDR만 인바운드 | `modules/security/main.tf` | 구현 완료 |
| 서비스 계정 관리 | AC-08 | OIDC 단기 토큰, Vault 동적 시크릿, SA 90일 로테이션 | `cluster-services/openbao/` | 구현 완료 |

---

## 2. 암호화 (CR)

| CSAP 통제 항목 | 항목 번호 | 기술 구현 (Technical Control) | 구현 파일 | 상태 |
|---------------|---------|------------------------------|---------|------|
| 저장 데이터 암호화 | CR-01 | Object Storage SSE-AES256, Terraform 상태 파일 암호화 | `environments/*/backend.tf` (`encrypt = true`) | 구현 완료 |
| 전송 데이터 암호화 | CR-02 | TLS 1.2+ 강제 (Ingress, 서비스 간 통신) | `cluster-services/cert-manager/` | 구현 완료 |
| 암호 키 관리 | CR-03 | Vault/OpenBao PKI — 내부 CA 발급, 90일 자동 갱신 | `cluster-services/openbao/` | 구현 완료 |
| 데이터베이스 암호화 | CR-04 | SCP DBaaS 저장 암호화 기본 활성화 | `modules/database/` | 구현 완료 |
| 시크릿 관리 | CR-05 | External Secrets Operator — Vault 연동, Git 평문 시크릿 금지 | `cluster-services/external-secrets/` | 구현 완료 |
| 이미지 서명 | CR-06 | Cosign 서명 + Kyverno 검증 정책 | `policies/kyverno/restrict-registries.yaml` | 구현 완료 |
| Cosign 키 보관 | CR-07 | 서명 키 Vault에 보관, CI 파이프라인 OIDC 발급 | `cluster-services/openbao/` | 구현 완료 |

---

## 3. 감사 및 로깅 (AU)

| CSAP 통제 항목 | 항목 번호 | 기술 구현 (Technical Control) | 구현 파일 | 상태 |
|---------------|---------|------------------------------|---------|------|
| 감사 로그 수집 | AU-01 | SCP CloudTrail + Argo CD 감사 로그 → Object Storage | `.github/workflows/gitops-sync.yaml` | 구현 완료 |
| 로그 무결성 보호 | AU-02 | 감사 로그 버킷 불변(Immutable) 설정, 별도 계정만 삭제 가능 | `environments/*/main.tf` (audit log bucket) | 구현 완료 |
| 로그 보관 기간 | AU-03 | 운영 로그 1년 보관 (CSAP 표준 등급 요구사항) | SCP Object Storage 수명 주기 정책 | 구현 완료 |
| 실시간 이상 탐지 | AU-04 | SCP 보안 모니터링 서비스 + 알람 설정 | `cluster-services/monitoring/` | 구현 완료 |
| 배포 이력 추적 | AU-05 | Argo CD Application 이벤트 로그 — 누가 언제 무엇을 배포했는지 기록 | Argo CD 감사 로그 | 구현 완료 |
| Terraform 변경 이력 | AU-06 | GitLab MR 이력 + tofu plan 출력 저장 | `.github/workflows/terraform-validate.yaml` | 구현 완료 |
| 드리프트 탐지 | AU-07 | 평일 KST 09:00 자동 드리프트 감지 (`schedule` 트리거) | `.github/workflows/gitops-sync.yaml` | 구현 완료 |

---

## 4. 시스템 및 통신 보호 (SC)

| CSAP 통제 항목 | 항목 번호 | 기술 구현 (Technical Control) | 구현 파일 | 상태 |
|---------------|---------|------------------------------|---------|------|
| 네트워크 분리 | SC-01 | VPC 환경별 분리 (dev/staging/prod 별도 VPC) | `modules/network/` | 구현 완료 |
| 방화벽 / Security Group | SC-02 | for_each CIDR 패턴, 최소 허용 원칙 | `modules/security/main.tf` | 구현 완료 |
| 컨테이너 격리 | SC-03 | Pod SecurityContext 필수 (`runAsNonRoot`, `readOnlyRootFilesystem`) | `policies/kyverno/require-run-as-nonroot.yaml` | 구현 완료 |
| 특권 컨테이너 금지 | SC-04 | Kyverno `disallow-privileged` + OPA `[SCP-SEC-003]` | `policies/opa/security.rego` | 구현 완료 |
| 레지스트리 통제 | SC-05 | `registry.example.com` 전용 허용, 외부 레지스트리 차단 | `policies/kyverno/restrict-registries.yaml` | 구현 완료 |
| 데이터 주권 | SC-06 | kr-west1/kr-east1 리전만 허용, OPA 정책 강제 | `policies/opa/data-sovereignty.rego` | 구현 완료 |
| 호스트 네임스페이스 격리 | SC-07 | hostPID/hostNetwork 차단 (`[SCP-SEC-006]`, `[SCP-SEC-007]`) | `policies/opa/security.rego` | 구현 완료 |
| NetworkPolicy | SC-08 | 앱별 NetworkPolicy 필수화 | `policies/kyverno/require-network-policy.yaml` | 구현 완료 |

---

## 5. 공급망 보안 (SS)

| CSAP 통제 항목 | 항목 번호 | 기술 구현 (Technical Control) | 구현 파일 | 상태 |
|---------------|---------|------------------------------|---------|------|
| 소프트웨어 구성 목록 (SBOM) | SS-01 | CycloneDX 형식 SBOM, CI 빌드 시 자동 생성 | `docs/security-requirements/supply-chain/image-signing-policy.md` | 절차 수립 |
| Terraform Provider 검증 | SS-02 | `.terraform.lock.hcl` 해시 고정, 공급망 위협 차단 | `environments/.terraform.lock.hcl` | 구현 완료 |
| 이미지 서명 검증 | SS-03 | Cosign + Rekor 투명성 로그, SLSA Level 2 | `policies/kyverno/restrict-registries.yaml` (verify-image-signatures) | 구현 완료 |
| 외부 의존성 감사 | SS-04 | Conftest Rego 정책으로 외부 Helm 차트 / 비인가 레지스트리 차단 | `policies/conftest/terraform/` | 구현 완료 |
| Provider 버전 고정 | SS-05 | `required_providers` 버전 범위 제한, `samsungcloudplatformv2 = "~> 3.1"` | `environments/*/providers.tf` | 구현 완료 |

---

## 6. 설정 관리 (CM)

| CSAP 통제 항목 | 항목 번호 | 기술 구현 (Technical Control) | 구현 파일 | 상태 |
|---------------|---------|------------------------------|---------|------|
| 기준선(Baseline) 설정 관리 | CM-01 | GitOps — Git이 유일한 진실 원천, 직접 변경 금지 | Argo CD 자동 동기화 | 구현 완료 |
| 변경 승인 절차 | CM-02 | MR + 코드 리뷰 승인 후 파이프라인 실행 | GitLab Branch Protection | 구현 완료 |
| 인프라 불변성 | CM-03 | prod `prevent_destroy = true`, lifecycle 보호 | `environments/prod/main.tf` | 구현 완료 |
| 설정 드리프트 탐지 | CM-04 | Argo CD self-heal + 일일 드리프트 감지 워크플로우 | `.github/workflows/gitops-sync.yaml` | 구현 완료 |
| Rego 정책 테스트 | CM-05 | OPA 단위 테스트 31개 (4개 파일) | `policies/opa/*_test.rego` | 구현 완료 |
| 태그 강제화 | CM-06 | `environment`, `team`, `managed-by` 태그 필수 | `policies/kyverno/require-labels.yaml` | 구현 완료 |

---

## 7. 사고 대응 (IR)

| CSAP 통제 항목 | 항목 번호 | 기술 구현 (Technical Control) | 구현 파일 | 상태 |
|---------------|---------|------------------------------|---------|------|
| 자격증명 침해 대응 | IR-01 | 단계별 플레이북 (탐지→격리→교체→복구) | `docs/security-requirements/incident-response/credential-breach-playbook.md` | 구현 완료 |
| 보안 이벤트 탐지 | IR-02 | SCP 보안 모니터링 + Argo CD 알람 | `cluster-services/monitoring/` | 구현 완료 |
| 모의 침투 테스트 | IR-03 | 반기별 침투 테스트 계획 | `docs/security-requirements/audit/pentest-plan.md` | 계획 수립 |

---

## CSAP 기술 구현 증거 수집 경로

```
security-evidence/
  compliance-evidence/
    ac/           # 접근 통제 증거 (접근 로그, RBAC 설정 스크린샷)
    cr/           # 암호화 증거 (키 관리 정책, 인증서 목록)
    au/           # 감사 로그 샘플 (월별 수집)
    sc/           # 네트워크 설정 증거 (Security Group 규칙)
    ss/           # 공급망 증거 (SBOM, 서명 검증 로그)
    cm/           # 설정 관리 증거 (MR 이력, 드리프트 탐지 결과)
```

---

## 관련 문서

| 문서 | 설명 |
|------|------|
| `docs/security-requirements/access-control/rbac-matrix.md` | 역할별 접근 권한 매트릭스 |
| `docs/security-requirements/supply-chain/image-signing-policy.md` | 이미지 서명 및 SBOM 정책 |
| `docs/security-requirements/threat-models/gitops-pipeline-threats.md` | 파이프라인 위협 모델 |
| `docs/security-requirements/audit/checklist-quarterly.md` | 분기별 감사 체크리스트 |
| `SECURITY.md` | 보안 정책 요약 |
| [CSAP 인증 기준 (KISA)](https://www.kisa.or.kr/cloudSecurity) | 공식 인증 기준 문서 |
