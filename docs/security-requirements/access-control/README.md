# 접근 제어 정책 (Access Control)

> 역할 기반 접근 제어(RBAC) 매트릭스 및 최소 권한 원칙 정책을 정의합니다.

**사용 시기**: 새 팀원 온보딩, 권한 검토, 역할 변경 승인 시 참조합니다.

---

## 네비게이션

- 상위: [`docs/security-requirements/`](../README.md)
- 관련 정책 자동화: [`policies/kyverno/`](../../../policies/kyverno/)
- 보안 운영 지침: [`docs/SECURITY.md`](../../SECURITY.md)

---

## 문서 목록

| 문서 | 내용 | 사용 시기 |
|------|------|-----------|
| [`rbac-matrix.md`](./rbac-matrix.md) | 팀·역할별 Argo CD / Terraform / 클러스터 접근 권한 매트릭스 | 권한 부여·변경 시 |

---

## 관련 자동화

| 파일 | 역할 |
|------|------|
| [`policies/kyverno/require-run-as-nonroot.yaml`](../../../policies/kyverno/require-run-as-nonroot.yaml) | 루트 실행 차단 (권한 상승 완화) |
| [`policies/kyverno/require-labels.yaml`](../../../policies/kyverno/require-labels.yaml) | 리소스 소유자 레이블 강제 |
| [`policies/opa/security.rego`](../../../policies/opa/security.rego) | Terraform 보안 정책 검증 |

---

## 관련 문서

- 위협 모델 (접근 제어 위협): [`threat-models/gitops-pipeline-threats.md`](../threat-models/gitops-pipeline-threats.md)
- 규제 요건 (CSAP 접근 통제): [`compliance/csap.md`](../compliance/csap.md)
- 분기 감사 항목: [`audit/checklist-quarterly.md`](../audit/checklist-quarterly.md)
