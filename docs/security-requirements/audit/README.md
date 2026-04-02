# 보안 감사 (Audit)

> 정기 보안 감사 체크리스트, 침투 테스트 계획서, 보안 리뷰 기준을 보관합니다.

**사용 시기**: 분기별 보안 감사 수행, 침투 테스트 준비, CI/CD 파이프라인 정책 검증 결과 검토 시 참조합니다.

---

## 네비게이션

- 상위: [`docs/security-requirements/`](../README.md)
- 관련 워크플로: [`.github/workflows/policy-check.yaml`](../../../.github/workflows/policy-check.yaml)
- 감사 증적 산출물 보관: [`security-evidence/`](../../../security-evidence/)
- 보안 운영 지침: [`docs/SECURITY.md`](../../SECURITY.md)

---

## 문서 목록

| 문서 | 내용 | 사용 시기 |
|------|------|-----------|
| [`checklist-quarterly.md`](./checklist-quarterly.md) | 분기별 보안 감사 체크리스트 | 매 분기 감사 수행 시 |
| [`pentest-plan.md`](./pentest-plan.md) | 침투 테스트 계획서 템플릿 | 연 1회 이상 침투 테스트 계획 수립 시 |

---

## 관련 자동화

| 파일 | 역할 |
|------|------|
| [`.github/workflows/policy-check.yaml`](../../../.github/workflows/policy-check.yaml) | PR마다 OPA/Conftest 정책 자동 검증 |
| [`.github/workflows/terraform-validate.yaml`](../../../.github/workflows/terraform-validate.yaml) | Terraform/OpenTofu 코드 유효성 검사 |
| [`policies/opa/`](../../../policies/opa/) | OPA 단위 테스트 포함 보안 정책 |

---

## 관련 문서

- 접근 제어 감사 항목: [`access-control/rbac-matrix.md`](../access-control/rbac-matrix.md)
- 규제 준수 감사 연계: [`compliance/`](../compliance/README.md)
- 인시던트 사후 감사: [`incident-response/`](../incident-response/README.md)
