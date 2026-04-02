# 보안 요구사항 문서 허브

> SCP GitOps 인프라의 **보안 요구사항, 규제 준수, 위협 모델** 종합 인덱스

이 폴더는 프로젝트가 준수해야 할 보안 요건과 컴플라이언스 기준을 정의합니다.
보안 구현 방법(설계·운영 지침)은 [`docs/SECURITY.md`](../SECURITY.md)를 참조하세요.
자동화된 Policy-as-Code는 [`policies/`](../../policies/)를 참조하세요.

---

## 문서 관계도

```mermaid
graph TD
    ROOT["📋 docs/security-requirements/\n(요구사항 정의)"]
    SECURITY["🔒 docs/SECURITY.md\n(설계·운영 지침)"]
    CLAUDE["⚙️ CLAUDE.md\n(개발 규칙)"]
    POLICIES["🤖 policies/\n(Policy-as-Code 자동화)"]
    EVIDENCE["🗂️ security-evidence/\n(감사 증적 산출물)"]

    ROOT -- "구현 방법" --> SECURITY
    ROOT -- "개발 제약" --> CLAUDE
    ROOT -- "자동 검증" --> POLICIES
    ROOT -- "증적 보관" --> EVIDENCE

    subgraph 보안_도메인
        AC["🔑 access-control/\nRBAC 매트릭스"]
        CM["📜 compliance/\n규제 준수 매핑"]
        TM["🎯 threat-models/\n위협 모델링"]
        SC["🔗 supply-chain/\n공급망 보안"]
        IR["🚨 incident-response/\n인시던트 대응"]
        AU["🔍 audit/\n보안 감사"]
    end

    ROOT --> AC
    ROOT --> CM
    ROOT --> TM
    ROOT --> SC
    ROOT --> IR
    ROOT --> AU

    AC -- "Kyverno 정책" --> POLICIES
    TM -- "OPA 정책" --> POLICIES
    SC -- "이미지 검증" --> POLICIES
    CM -- "컴플라이언스 체크" --> POLICIES
    AU -- "감사 결과" --> EVIDENCE
    IR -- "인시던트 로그" --> EVIDENCE
```

---

## 보안 도메인별 문서 목록

| 도메인 | 폴더 | 핵심 문서 | 관련 자동화 |
|--------|------|-----------|-------------|
| 접근 제어 | [`access-control/`](./access-control/) | RBAC 매트릭스, 최소 권한 정책 | [`kyverno/`](../../policies/kyverno/) |
| 규제 준수 | [`compliance/`](./compliance/) | PIPA, CSAP, ISO 27001, SOC 2 매핑 | [`conftest/`](../../policies/conftest/) |
| 위협 모델링 | [`threat-models/`](./threat-models/) | GitOps 파이프라인 위협 분석 (STRIDE) | [`opa/`](../../policies/opa/) |
| 공급망 보안 | [`supply-chain/`](./supply-chain/) | 이미지 서명 정책, SBOM | [`kyverno/restrict-registries.yaml`](../../policies/kyverno/restrict-registries.yaml) |
| 인시던트 대응 | [`incident-response/`](./incident-response/) | 자격 증명 침해 플레이북 | — |
| 보안 감사 | [`audit/`](./audit/) | 분기별 체크리스트, 침투 테스트 계획 | [`policy-check.yaml`](../../.github/workflows/policy-check.yaml) |

---

## 빠른 참조: 상황별 문서 가이드

| 상황 | 참조 문서 |
|------|-----------|
| 새 팀원의 접근 권한을 설정해야 할 때 | [`access-control/rbac-matrix.md`](./access-control/rbac-matrix.md) |
| CSAP/ISO 인증 심사를 준비할 때 | [`compliance/csap.md`](./compliance/csap.md), [`compliance/iso27001.md`](./compliance/iso27001.md) |
| 개인정보 처리 관련 요건을 확인할 때 | [`compliance/pipa.md`](./compliance/pipa.md) |
| 새 컴포넌트 도입 전 위협을 분석할 때 | [`threat-models/gitops-pipeline-threats.md`](./threat-models/gitops-pipeline-threats.md) |
| 컨테이너 이미지 정책을 수립할 때 | [`supply-chain/image-signing-policy.md`](./supply-chain/image-signing-policy.md) |
| 자격 증명이 유출됐을 때 (P1 긴급) | [`incident-response/credential-breach-playbook.md`](./incident-response/credential-breach-playbook.md) |
| Terraform Provider 정책을 검토할 때 | [`incident-response/terraform-provider-policy.md`](./incident-response/terraform-provider-policy.md) |
| 분기별 보안 감사를 수행할 때 | [`audit/checklist-quarterly.md`](./audit/checklist-quarterly.md) |
| 침투 테스트를 계획할 때 | [`audit/pentest-plan.md`](./audit/pentest-plan.md) |
| SOC 2 감사 대응을 준비할 때 | [`compliance/soc2.md`](./compliance/soc2.md), [`audit/checklist-quarterly.md`](./audit/checklist-quarterly.md) |

---

## 타 문서와의 관계

### `docs/SECURITY.md` — 보안 구현·운영 지침
`SECURITY.md`는 **"어떻게 구현하는가"** 를 다룹니다.
이 폴더(`security-requirements/`)는 **"무엇을 충족해야 하는가"** 를 정의합니다.

- 인시던트 심각도 분류(P1~P4) 정의 → `SECURITY.md`
- 분류 기준에 따른 실행 절차 → [`incident-response/`](./incident-response/)

### `CLAUDE.md` — 개발 시 보안 규칙
`CLAUDE.md`는 Claude Code 작업 시 지켜야 할 보안 제약(하드코딩 금지, 허용 리전 등)을 정의합니다.
이 폴더의 정책을 코딩 규칙으로 구체화한 것입니다.

### `policies/` — Policy-as-Code 자동화
이 폴더의 요구사항을 자동 검증하는 코드입니다.

| 정책 엔진 | 경로 | 검증 대상 |
|-----------|------|-----------|
| OPA (Rego) | [`policies/opa/`](../../policies/opa/) | Terraform 리소스, Kubernetes 매니페스트 |
| Kyverno | [`policies/kyverno/`](../../policies/kyverno/) | 런타임 Pod 보안 정책 |
| Conftest | [`policies/conftest/`](../../policies/conftest/) | Terraform plan 사전 검증 |

CI/CD 파이프라인에서의 정책 검증: [`.github/workflows/policy-check.yaml`](../../.github/workflows/policy-check.yaml)

---

## 문서 작성 원칙

1. **변경 이력**: 모든 문서는 Git PR을 통해 리뷰 후 머지합니다.
2. **언어**: 문서는 한국어로 작성합니다. 기술 용어는 영어 병기를 허용합니다.
3. **민감 정보**: 실제 자격 증명, 내부 IP, 개인 식별 정보는 절대 포함하지 않습니다.
4. **링크 우선**: 내용 중복 대신 다른 문서로의 링크를 사용합니다.
5. **증적 분리**: 감사 증적 산출물은 [`security-evidence/`](../../security-evidence/)에 보관합니다.

---

## 관련 문서

- 보안 설계·운영 지침: [`docs/SECURITY.md`](../SECURITY.md)
- OPA 정책: [`policies/opa/`](../../policies/opa/)
- Kyverno 정책: [`policies/kyverno/`](../../policies/kyverno/)
- Conftest 정책: [`policies/conftest/`](../../policies/conftest/)
- CI/CD 정책 검증: [`.github/workflows/policy-check.yaml`](../../.github/workflows/policy-check.yaml)
- 감사 증적: [`security-evidence/`](../../security-evidence/)
