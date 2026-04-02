# 인시던트 대응 플레이북 (Incident Response)

> 보안 인시던트 유형별 단계별 대응 절차를 정의합니다.
> `docs/SECURITY.md`의 인시던트 분류표(P1~P4)를 실행 가능한 절차서로 확장합니다.

**사용 시기**: 보안 인시던트 발생 즉시, 또는 인시던트 대응 훈련 시 참조합니다.
P1(치명) 인시던트는 해당 플레이북을 즉각 실행하고 [`security-evidence/`](../../../security-evidence/)에 타임라인을 기록하세요.

---

## 네비게이션

- 상위: [`docs/security-requirements/`](../README.md)
- 인시던트 심각도 분류(P1~P4): [`docs/SECURITY.md`](../../SECURITY.md)
- 인시던트 로그 보관: [`security-evidence/`](../../../security-evidence/)
- 분기 감사 사후 검토: [`audit/checklist-quarterly.md`](../audit/checklist-quarterly.md)

---

## 플레이북 목록

| 문서 | 인시던트 유형 | 심각도 | 사용 시기 |
|------|--------------|--------|-----------|
| [`credential-breach-playbook.md`](./credential-breach-playbook.md) | 자격 증명 침해 | P1 — 치명 | API 키·비밀번호 유출 의심 즉시 |
| `terraform-provider-policy.md` | Terraform Provider 정책 위반 | P2 — 높음 | 미승인 Provider 사용 감지 시 (문서 준비 중) |

---

## 인시던트 심각도별 대응 원칙

| 심각도 | 정의 | 초기 대응 시간 | 플레이북 |
|--------|------|---------------|----------|
| P1 — 치명 | 자격 증명 유출, 데이터 침해, 서비스 전면 중단 | 15분 이내 | [`credential-breach-playbook.md`](./credential-breach-playbook.md) |
| P2 — 높음 | 미승인 접근 시도, 정책 위반, 부분 장애 | 1시간 이내 | [`terraform-provider-policy.md`](./terraform-provider-policy.md) |
| P3 — 중간 | 이상 징후 감지, 설정 오류 | 4시간 이내 | — |
| P4 — 낮음 | 경미한 정책 경고, 일반 보안 이벤트 | 24시간 이내 | — |

> P3/P4 플레이북은 추후 추가 예정입니다.

---

## 관련 자동화

| 파일 | 역할 |
|------|------|
| [`.github/workflows/policy-check.yaml`](../../../.github/workflows/policy-check.yaml) | 정책 위반 사전 탐지 (P2 예방) |
| [`policies/opa/security.rego`](../../../policies/opa/security.rego) | 보안 정책 위반 자동 차단 |

---

## 관련 문서

- 위협 시나리오 사전 분석: [`threat-models/gitops-pipeline-threats.md`](../threat-models/gitops-pipeline-threats.md)
- 공급망 침해 대응: [`supply-chain/image-signing-policy.md`](../supply-chain/image-signing-policy.md)
- 규제 위반 시 컴플라이언스 요건: [`compliance/`](../compliance/README.md)
