<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# architecture/ — 시스템 아키텍처 상세 분석

SCP GitOps 인프라의 **설계, 토폴로지, 보안 구조**를 주제별로 정리한 디렉토리입니다.

---

## 목적

신규 팀원이 시스템 구조를 이해하고, 아키텍트가 설계 결정을 참고하며, 개발자가 배포 흐름을 파악하도록 지원합니다.

---

## 주요 파일

| 파일 | 설명 | 대상 |
|------|------|------|
| [`overview.md`](./overview.md) | **전체 시스템 개요** — 4-레이어 구조, Provider v2, 기술 스택 | 신규 팀원, 아키텍트 |
| [`network-topology.md`](./network-topology.md) | **네트워크 토폴로지** — VPC, 서브넷, 보안그룹, Squid 프록시 | 네트워크 엔지니어 |
| [`gitops-flow.md`](./gitops-flow.md) | **GitOps 워크플로우** — 개발자 → Git → CI/CD → ArgoCD → K8s | 개발팀, DevOps |
| [`security-architecture.md`](./security-architecture.md) | **보안 아키텍처** — 정책 계층, 인증/인가, 암호화, 시크릿 관리 | 보안팀 |
| [`incident-response-flow.md`](./incident-response-flow.md) | **인시던트 대응 흐름** — 감지 → 분류 → 대응 → 복구 | 인시던트 대응팀 |

---

## 문서 간 관계

```
overview.md (전체 개요)
  ├── network-topology.md (네트워크)
  ├── gitops-flow.md (배포 프로세스)
  ├── security-architecture.md (보안)
  └── incident-response-flow.md (인시던트)
```

---

## AI 에이전트를 위한 가이드

### 이 디렉토리에서 작업할 때

1. **먼저 읽을 파일**: 모든 작업 전에 `overview.md`로 시스템 구조를 이해하세요.

2. **아키텍처 질문 대응**:
   - "시스템이 어떻게 구성되어 있나?" → `overview.md`
   - "네트워크는 어떻게 설계되었나?" → `network-topology.md`
   - "CI/CD 흐름은?" → `gitops-flow.md`
   - "보안은 어떻게 보장되나?" → `security-architecture.md`
   - "장애 발생 시 대응 절차는?" → `incident-response-flow.md`

3. **문서 작성/수정 시**:
   - 한국어로 작성하세요.
   - 기술 용어는 영어 병기 (예: "SKE(Kubernetes Elastic)")
   - 마크다운 헤딩(H2~H4), 테이블, 코드 블록 사용
   - 다이어그램은 Mermaid 형식으로 작성하세요.

### 문서 업데이트 시 주의사항

- **순서 중요**: overview.md → 각 주제별 문서
- **상호 참조**: 각 문서는 다른 문서로 링크 (상대 경로)
- **민감 정보 제외**: 실제 IP, 자격 증명, 개인 정보 금지
- **최신화**: 새 컴포넌트 추가 시 overview.md와 해당 주제 문서 모두 수정

---

## 의존성

- **상위**: `../AGENTS.md`, `../ARCHITECTURE.md`
- **관련**: `../NETWORK.md`, `../SECURITY.md`, `../PROVISIONING.md`
- **참고**: `../../CLAUDE.md` (개발 규칙), `../../Makefile` (배포 명령)

---

## 문서 선택 도우미

| 현황 | 참조 문서 |
|------|-----------|
| 처음 이 프로젝트를 이해하고 싶다 | `overview.md` |
| 4-레이어 구조를 알고 싶다 | `overview.md` |
| SCP Provider v2 설정을 이해하고 싶다 | `overview.md` |
| VPC/서브넷/보안그룹 구조를 알고 싶다 | `network-topology.md` |
| GitOps 배포 과정을 알고 싶다 | `gitops-flow.md` |
| 정책, 인증, 암호화 설계를 알고 싶다 | `security-architecture.md` |
| 장애 시 대응 절차를 알고 싶다 | `incident-response-flow.md` |
