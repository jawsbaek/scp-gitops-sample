<!-- Generated: 2026-04-02 | Parent: ../README.md -->

# docs/ — 문서 최상위 네비게이션

SCP GitOps 인프라의 **모든 문서 진입점**입니다. 각 하위 디렉토리는 역할별 문서를 담당합니다.

---

## 목적

- **아키텍처 학습**: `architecture/` — 시스템 설계, 네트워크, 보안 구조
- **운영 가이드**: `guides/` — 문제 해결, DR, 모니터링, IaC 개발
- **장애 대응**: `runbooks/` — 컴포넌트별 단계별 복구 절차
- **기술 연구**: `research/` — PoC, 성능 분석, 버전 평가
- **코드 리뷰**: `review/` — 시스템별 코드 감사 결과, 개선점 추적
- **보안 요구사항**: `security-requirements/` — 규제 준수, 위협 모델, 컴플라이언스

---

## 주요 파일 구조

| 파일/폴더 | 설명 | 대상 |
|-----------|------|------|
| [`ARCHITECTURE.md`](./ARCHITECTURE.md) | SCP 아키텍처 개요 (4-레이어, Provider v2, 환경 구성) | 아키텍트, 신규 팀원 |
| [`SECURITY.md`](./SECURITY.md) | 보안 설계 및 운영 지침 (정책, 암호화, 인증) | 보안 담당자, 운영팀 |
| [`PROVISIONING.md`](./PROVISIONING.md) | 환경 구축 단계별 절차 (dev/staging/prod) | 인프라 엔지니어 |
| [`NETWORK.md`](./NETWORK.md) | 네트워크 토폴로지, 포트, 방화벽 규칙 | 네트워크 엔지니어 |
| [`BRANCHING.md`](./BRANCHING.md) | Git 브랜치 전략, 배포 프로세스 | 개발팀, DevOps |
| [`operator-guide.md`](./operator-guide.md) | Day-0~2 전체 운영 절차 (필독) | 운영자 |
| [`FAQ.md`](./FAQ.md) | 자주 묻는 질문 및 빠른 답변 | 모든 팀원 |
| [`architecture/`](./architecture/AGENTS.md) | 아키텍처 상세 분석 | 아키텍트 |
| [`guides/`](./guides/AGENTS.md) | 주제별 실무 가이드 (트러블슈팅, DR, 정책 개발) | 운영자, 개발팀 |
| [`runbooks/`](./runbooks/AGENTS.md) | 컴포넌트별 장애 대응 런북 | 인시던트 대응팀 |
| [`research/`](./research/AGENTS.md) | 기술 조사 결과 (eBPF, Tekton/Argo, OpenBao) | 아키텍트, 플랫폼팀 |
| [`review/`](./review/AGENTS.md) | 시스템별 코드 리뷰 및 개선 추적 | 코드 리뷰어, 개발팀 |
| [`security-requirements/`](./security-requirements/AGENTS.md) | 규제 준수, RBAC, 위협 모델, 인시던트 대응 | 보안팀, 준수팀 |

---

## AI 에이전트를 위한 가이드

### 이 디렉토리에서 작업할 때

1. **문서 검색**: 상황에 맞는 디렉토리를 선택하세요.
   - 시스템 구조 이해 → `architecture/AGENTS.md`
   - 장애 발생 → `guides/AGENTS.md` → `runbooks/AGENTS.md`
   - 정책/보안 → `security-requirements/AGENTS.md`
   - 코드 문제 → `review/AGENTS.md`
   - 기술 평가 → `research/AGENTS.md`

2. **각 하위 AGENTS.md 참조**: 각 디렉토리의 `AGENTS.md` 파일이 그 디렉토리의 **목적, 파일 목록, 의존성**을 정의합니다.

3. **문서 작성/수정 시**:
   - 기존 문서 스타일을 따르세요 (한국어, 마크다운, 테이블, 코드 블록)
   - 하위 디렉토리의 `AGENTS.md` 파일을 먼저 읽어 그 디렉토리의 역할을 파악하세요.
   - 상위 `docs/AGENTS.md`에 링크를 추가하세요.

### 문서 업데이트 시 주의사항

- `README.md`는 하위 `architecture/`, `guides/`, `runbooks/`, `research/`, `review/`, `security-requirements/` 등의 허브입니다.
- 새 문서 추가 시 해당 디렉토리의 `README.md`와 `AGENTS.md`를 모두 업데이트하세요.
- 민감 정보(자격 증명, IP, 개인 정보)는 절대 포함하지 마세요.
- 링크는 상대 경로로 작성하세요 (예: `./architecture/network-topology.md`).

---

## 의존성

- **상위**: `README.md` (프로젝트 루트)
- **하위**: 각 디렉토리의 `AGENTS.md` 및 `README.md`
- **관련**: `CLAUDE.md`, `Makefile`, `.github/workflows/`

---

## 빠른 네비게이션

```
docs/
├── AGENTS.md           ← 당신은 여기입니다
├── ARCHITECTURE.md     ← 시스템 설계 개요
├── SECURITY.md         ← 보안 운영 지침
├── operator-guide.md   ← Day-0~2 필독
├── FAQ.md              ← 빠른 답변
│
├── architecture/AGENTS.md    ← 아키텍처 상세
├── guides/AGENTS.md          ← 가이드 목록
├── runbooks/AGENTS.md        ← 런북 목록
├── research/AGENTS.md        ← 연구 결과
├── review/AGENTS.md          ← 코드 리뷰
└── security-requirements/AGENTS.md ← 보안 요구사항
```
