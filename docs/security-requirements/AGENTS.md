<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# security-requirements/ — 보안 요구사항 및 규제 준수

**보안 요구사항, 규제 준수, 위협 모델, 인시던트 대응**을 정의하고 추적하는 디렉토리입니다.

---

## 목적

프로젝트가 준수해야 할 보안 정책과 규제 요건을 명확히 하고, 자동화된 Policy-as-Code로 검증합니다.

---

## 주요 파일 구조

```
security-requirements/
├── AGENTS.md                          ← 당신은 여기입니다
├── README.md                          ← 문서 허브
├── access-control/                    ← RBAC, 최소 권한
│   ├── README.md
│   └── rbac-matrix.md
├── compliance/                        ← 규제 준수 (PIPA, SOC2, ISO, CSAP)
│   ├── README.md
│   ├── pipa.md
│   ├── soc2.md
│   ├── iso27001.md
│   └── csap.md
├── threat-models/                     ← 위협 분석 (STRIDE)
│   ├── README.md
│   └── gitops-pipeline-threats.md
├── supply-chain/                      ← 이미지 서명, 공급망 보안
│   ├── README.md
│   ├── image-signing-policy.md
│   └── terraform-provider-policy.md
├── incident-response/                 ← 인시던트 대응 플레이북
│   ├── README.md
│   └── credential-breach-playbook.md
└── audit/                             ← 보안 감사
    ├── README.md
    ├── checklist-quarterly.md
    └── pentest-plan.md
```

---

## 주요 파일

| 폴더 | 핵심 문서 | 관련 자동화 | 담당자 |
|------|----------|----------|--------|
| **access-control/** | [`rbac-matrix.md`](./access-control/rbac-matrix.md) | [`kyverno/`](../../policies/kyverno/) | 보안팀 |
| **compliance/** | [`pipa.md`](./compliance/pipa.md), [`soc2.md`](./compliance/soc2.md) | [`conftest/`](../../policies/conftest/) | 컴플라이언스팀 |
| **threat-models/** | [`gitops-pipeline-threats.md`](./threat-models/gitops-pipeline-threats.md) | [`opa/`](../../policies/opa/) | 아키텍트 |
| **supply-chain/** | [`image-signing-policy.md`](./supply-chain/image-signing-policy.md) | Kyverno 정책 | 보안팀 |
| **incident-response/** | [`credential-breach-playbook.md`](./incident-response/credential-breach-playbook.md) | — | 인시던트 대응팀 |
| **audit/** | [`checklist-quarterly.md`](./audit/checklist-quarterly.md) | — | 감사팀 |

---

## 상황별 문서 가이드

| 상황 | 참조 문서 |
|------|----------|
| 새 팀원의 접근 권한 설정 | [`access-control/rbac-matrix.md`](./access-control/rbac-matrix.md) |
| CSAP/ISO 인증 심사 준비 | [`compliance/csap.md`](./compliance/csap.md), [`compliance/iso27001.md`](./compliance/iso27001.md) |
| 개인정보 처리 법규 확인 | [`compliance/pipa.md`](./compliance/pipa.md) |
| 신규 컴포넌트 도입 전 위협 분석 | [`threat-models/gitops-pipeline-threats.md`](./threat-models/gitops-pipeline-threats.md) |
| 컨테이너 이미지 정책 수립 | [`supply-chain/image-signing-policy.md`](./supply-chain/image-signing-policy.md) |
| **P1 긴급: 자격 증명 유출** | [`incident-response/credential-breach-playbook.md`](./incident-response/credential-breach-playbook.md) |
| Terraform Provider 정책 검토 | [`supply-chain/terraform-provider-policy.md`](./supply-chain/terraform-provider-policy.md) |
| 분기별 보안 감사 수행 | [`audit/checklist-quarterly.md`](./audit/checklist-quarterly.md) |
| 침투 테스트 계획 | [`audit/pentest-plan.md`](./audit/pentest-plan.md) |
| SOC 2 감사 대응 | [`compliance/soc2.md`](./compliance/soc2.md), [`audit/checklist-quarterly.md`](./audit/checklist-quarterly.md) |

---

## AI 에이전트를 위한 가이드

### 이 디렉토리에서 작업할 때

1. **요구사항 정의 vs 구현 지침**:
   - **이 폴더** (`security-requirements/`): "무엇을 충족해야 하는가?" 정의
   - **`../SECURITY.md`**: "어떻게 구현하는가?" 구현 지침
   - **`CLAUDE.md`**: "개발 시 지켜야 할 규칙"

2. **상황별 문서 선택**:
   - RBAC 문제 → `access-control/`
   - 규제 심사 → `compliance/`
   - 위협 평가 → `threat-models/`
   - 이미지/공급망 → `supply-chain/`
   - 인시던트 → `incident-response/`
   - 감사/감시 → `audit/`

3. **문서 작성 시**:
   - **객관성**: 규제 원문, 업계 표준 참고
   - **링크**: 관련 정책, Policy-as-Code 자동화로의 링크
   - **체크리스트**: 구체적인 검증 항목 제공
   - **증적**: 감사 증적은 `security-evidence/` 폴더로 분리

### 문서 업데이트 시 주의사항

- **민감 정보 제외**: 실제 자격 증명, 내부 IP, 개인 정보 금지
- **버전 명시**: 규제, 정책 문서 버전 및 유효 기간 기록
- **변경 이력**: 모든 정책 변경은 Git PR 거쳐 리뷰 후 머지
- **번역**: 영문 규제는 한국어 요약 + 링크 병기
- **자동화 연결**: 수동 검증 대신 Policy-as-Code 자동화 우선

---

## Policy-as-Code 자동화 맵

| 정책 엔진 | 경로 | 검증 대상 | 트리거 |
|-----------|------|---------|--------|
| **OPA (Rego)** | [`policies/opa/`](../../policies/opa/) | Terraform, Kubernetes | `policy-check.yaml` |
| **Kyverno** | [`policies/kyverno/`](../../policies/kyverno/) | 런타임 Pod 정책 | 클러스터 진입 시 |
| **Conftest** | [`policies/conftest/`](../../policies/conftest/) | Terraform plan | `policy-check.yaml` |

---

## 의존성

- **상위**: `../AGENTS.md`, `../README.md`
- **관련**: `../SECURITY.md`, `../architecture/security-architecture.md`
- **구현**: `../../policies/opa/`, `../../policies/kyverno/`, `../../policies/conftest/`
- **참고**: `../../CLAUDE.md` (개발 규칙), `../../.github/workflows/policy-check.yaml` (CI/CD)
- **증적**: `../../security-evidence/` (감사 산출물)

---

## 중요 용어 정의

| 용어 | 설명 |
|------|------|
| **요구사항** (이 폴더) | "무엇을 충족해야 하는가?" — PIPA, ISO, STRIDE 등 |
| **정책** (`SECURITY.md`) | "어떻게 충족하는가?" — 구체적 설계 및 절차 |
| **규칙** (`CLAUDE.md`) | "개발 시 지켜야 할 제약" — 하드코딩 금지, 허용 리전 등 |
| **자동화** (`policies/`) | "정책의 코드화" — OPA, Kyverno, Conftest |
