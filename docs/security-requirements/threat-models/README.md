# 위협 모델링 (Threat Models)

> GitOps 파이프라인 및 인프라 컴포넌트별 위협 모델링 문서입니다.
> STRIDE 또는 PASTA 방법론을 사용하여 위협을 식별하고 대응 방안을 정의합니다.

**사용 시기**: 신규 컴포넌트 도입 전, 아키텍처 변경 시, 보안 설계 리뷰 시 참조합니다.
위협 모델은 Policy-as-Code 작성의 기초가 되므로 `policies/` 변경 시에도 함께 검토하세요.

---

## 네비게이션

- 상위: [`docs/security-requirements/`](../README.md)
- 위협 대응 정책 자동화: [`policies/opa/`](../../../policies/opa/)
- 인시던트 대응 절차: [`incident-response/`](../incident-response/README.md)
- 보안 운영 지침: [`docs/SECURITY.md`](../../SECURITY.md)

---

## 문서 목록

| 문서 | 대상 컴포넌트 | 방법론 | 사용 시기 |
|------|--------------|--------|-----------|
| [`gitops-pipeline-threats.md`](./gitops-pipeline-threats.md) | GitOps 파이프라인 (Git → Argo CD → 클러스터) | STRIDE | GitOps 구성 변경 시 |

---

## STRIDE 위협 분류 요약

| 위협 유형 | 설명 | 주요 대응 정책 |
|-----------|------|---------------|
| **S**poofing (스푸핑) | 신원 위조, 미인증 접근 | `rbac-matrix.md`, OIDC 인증 |
| **T**ampering (변조) | 코드·설정 무단 변경 | Git 서명, OPA 정책 |
| **R**epudiation (부인) | 행위 부인, 감사 로그 부재 | `audit/checklist-quarterly.md` |
| **I**nformation Disclosure (정보 노출) | 민감 정보 유출 | `supply-chain/`, `compliance/pipa.md` |
| **D**enial of Service (서비스 거부) | 가용성 침해 | 리소스 제한 정책, `resource-limits.yaml` |
| **E**levation of Privilege (권한 상승) | 불법 권한 획득 | `restrict-privilege-escalation.yaml` |

---

## 관련 자동화

| 파일 | 역할 |
|------|------|
| [`policies/opa/security.rego`](../../../policies/opa/security.rego) | 위협 대응 보안 정책 자동 검증 |
| [`policies/opa/networking.rego`](../../../policies/opa/networking.rego) | 네트워크 위협 대응 정책 |
| [`policies/kyverno/require-run-as-nonroot.yaml`](../../../policies/kyverno/require-run-as-nonroot.yaml) | 권한 상승(E) 위협 — 루트 실행 차단 |
| [`policies/kyverno/resource-limits.yaml`](../../../policies/kyverno/resource-limits.yaml) | 서비스 거부(D) 위협 완화 |

---

## 관련 문서

- 위협 실현 시 대응 절차: [`incident-response/`](../incident-response/README.md)
- 접근 제어 위협 대응: [`access-control/rbac-matrix.md`](../access-control/rbac-matrix.md)
- 공급망 위협 대응: [`supply-chain/image-signing-policy.md`](../supply-chain/image-signing-policy.md)
- 규제 준수 위협 관리: [`compliance/iso27001.md`](../compliance/iso27001.md)
