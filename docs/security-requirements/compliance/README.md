# 규제 준수 요구사항 (Compliance)

> 외부 규제 및 인증 프레임워크의 요구사항을 SCP GitOps 인프라에 매핑합니다.

**사용 시기**: 인증 심사 준비, 개인정보 처리 요건 확인, 외부 감사 대응, 신규 규제 준수 여부 검토 시 참조합니다.

---

## 네비게이션

- 상위: [`docs/security-requirements/`](../README.md)
- 정책 자동화: [`policies/conftest/terraform/`](../../../policies/conftest/terraform/)
- 보안 운영 지침: [`docs/SECURITY.md`](../../SECURITY.md)
- 감사 체크리스트: [`audit/checklist-quarterly.md`](../audit/checklist-quarterly.md)

---

## 문서 목록

| 문서 | 규제/인증 | 사용 시기 |
|------|-----------|-----------|
| [`pipa.md`](./pipa.md) | 개인정보 보호법 (PIPA) | 개인정보 처리 기능 개발·변경 시 |
| [`csap.md`](./csap.md) | 클라우드 보안 인증제 (CSAP) | CSAP 인증 취득·갱신 준비 시 |
| [`iso27001.md`](./iso27001.md) | ISO/IEC 27001 정보보안 관리체계 | ISO 27001 인증 심사 대응 시 |
| [`soc2.md`](./soc2.md) | SOC 2 Type II Trust Services Criteria | SOC 2 감사 준비 시 |

---

## 규제별 핵심 요건 요약

| 규제 | 주요 통제 항목 | 관련 SCP 정책 |
|------|---------------|---------------|
| PIPA | 개인정보 암호화, 접근 로그, 보존 기간 | `opa/data-sovereignty.rego` |
| CSAP | 접근 통제, 암호화, 취약점 관리 | `kyverno/`, `opa/security.rego` |
| ISO 27001 | 위험 관리, 사고 대응, 가용성 | `threat-models/`, `incident-response/` |
| SOC 2 | 가용성, 기밀성, 처리 무결성 | `audit/checklist-quarterly.md` |

---

## 관련 자동화

| 파일 | 역할 |
|------|------|
| [`policies/conftest/terraform.rego`](../../../policies/conftest/terraform.rego) | 허용 리전, 필수 태그, 암호화 등 Terraform plan 통합 정책 검증 |
| [`policies/opa/data-sovereignty.rego`](../../../policies/opa/data-sovereignty.rego) | 데이터 주권(한국 리전) 정책 |

---

## 관련 문서

- 접근 통제 세부 정책: [`access-control/rbac-matrix.md`](../access-control/rbac-matrix.md)
- 공급망 보안 요건: [`supply-chain/image-signing-policy.md`](../supply-chain/image-signing-policy.md)
- 분기별 컴플라이언스 점검: [`audit/checklist-quarterly.md`](../audit/checklist-quarterly.md)
