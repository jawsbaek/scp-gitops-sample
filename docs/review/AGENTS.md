<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# review/ — 시스템별 코드 리뷰 및 개선 추적

**SCP GitOps 프로젝트의 체계적인 코드 리뷰 결과**를 도메인별로 기록한 디렉토리입니다.

---

## 목적

코드 리뷰를 통해 발견된 이슈를 **심각도별로 분류·추적**하고, 개선 이력을 기록하여 동일한 실수 반복을 방지합니다.

---

## 주요 파일

| 파일 | 범위 | CRITICAL | HIGH | MEDIUM | 상태 |
|------|------|:--------:|:----:|:------:|------|
| [`01-terraform-iac.md`](./01-terraform-iac.md) | `modules/`, `environments/` | 3 | 2 | 3 | 부분 수정 |
| [`02-gitops-control-plane.md`](./02-gitops-control-plane.md) | `gitops-control-plane/` | 2 | 2 | 2 | 부분 수정 |
| [`03-cluster-services.md`](./03-cluster-services.md) | `cluster-services/` | 0 | 3 | 3 | 부분 수정 |
| [`04-policy-as-code.md`](./04-policy-as-code.md) | `policies/opa/`, `policies/kyverno/` | 4 | 2 | 2 | 향후 작업 |
| [`05-cicd-automation.md`](./05-cicd-automation.md) | `.github/workflows/`, `Makefile` | 2 | 2 | 3 | 향후 작업 |
| [`06-app-manifests.md`](./06-app-manifests.md) | `app-manifests/` | 1 | 1 | 3 | 부분 수정 |
| [`07-code-review-fixes.md`](./07-code-review-fixes.md) | 통합 수정 (14건 일괄) | 3 | 5 | 4 | **완료** |
| [`QUALITY-CHECKLIST.md`](./QUALITY-CHECKLIST.md) | 코드 리뷰 체크리스트 | — | — | — | 참고 |

---

## 전체 이슈 현황

### 도메인별 집계

| 도메인 | CRITICAL | HIGH | MEDIUM | 합계 |
|--------|:--------:|:----:|:------:|:----:|
| Terraform IaC | 3 | 2 | 3 | 8 |
| GitOps 컨트롤 플레인 | 2 | 2 | 2 | 6 |
| 클러스터 서비스 | 0 | 3 | 3 | 6 |
| Policy-as-Code | 4 | 2 | 2 | 8 |
| CI/CD 자동화 | 2 | 2 | 3 | 7 |
| 앱 매니페스트 | 1 | 1 | 3 | 5 |
| **합계 (01~06번)** | **12** | **12** | **16** | **40** |

### 수정 현황

| 진행 상태 | 항목 수 | 주요 내용 |
|-----------|--------|---------|
| **완료** (07번) | 14건 | iTop DB, NetworkPolicy, Pod Security Standards 등 |
| **진행 중** | 0건 | — |
| **향후 작업** | 26건 | OPA 정책, prevent_destroy, YAML 들여쓰기 등 |

---

## 심각도 기준

| 수준 | 기준 | 예시 |
|------|------|------|
| **CRITICAL** | 프로덕션 장애, 데이터 유출, 정책 완전 무효화 가능 | 자격 증명 하드코딩, 정책 미작동 |
| **HIGH** | 보안 취약점, 기능 오작동, 운영 불가 위험 | RBAC 부족, 암호화 미적용 |
| **MEDIUM** | 코드 품질, 운영 불편, 부분적 기능 누락 | 코드 중복, 주석 부족 |
| **LOW** | 스타일, 네이밍, 의도 명확화 | 변수명, 포맷팅 |

---

## AI 에이전트를 위한 가이드

### 이 디렉토리에서 작업할 때

1. **코드 리뷰 수행**:
   - 먼저 `QUALITY-CHECKLIST.md` 검토
   - 01~06 리뷰 문서 읽어 과거 발견 사항 학습
   - 새로운 코드 스캔 후 이슈 분류

2. **이슈 분류 기준**:
   - **CRITICAL**: 보안, 데이터 손실, 완전 기능 정지 위험
   - **HIGH**: 기능 오작동, 운영 불가, 보안 취약점
   - **MEDIUM**: 코드 품질, 유지보수성, 부분 기능 누락
   - **LOW**: 스타일, 주석, 명확성

3. **문서 작성 형식**:
   ```markdown
   ## XX 영역명
   
   **파일**: 검토 대상 파일 경로
   
   ### 주요 발견 사항
   | ID | 심각도 | 내용 | 상태 |
   
   ### 핵심 교훈
   - 배운 점 1
   - 배운 점 2
   ```

4. **개선 추적**:
   - 해결된 이슈 → 07번 리뷰에 추가
   - 미해결 이슈 → 향후 작업 우선순위 명시
   - 예방 방법 → QUALITY-CHECKLIST에 항목 추가

### 문서 업데이트 시 주의사항

- **학습 포인트 우선**: 단순 버그 나열이 아닌 "왜 문제인가" 설명
- **보안 매핑**: 각 이슈를 `CLAUDE.md` 보안 정책과 연결
- **버전 명시**: 검토 대상 소프트웨어 버전 명시 (예: Terraform 1.5.0, Kubernetes 1.27)
- **재현 가능성**: 동료가 동일한 문제를 찾을 수 있도록 충분한 컨텍스트 제공

---

## 수정 우선순위 TOP 5 (미해결 항목)

1. **SKE/VPC `prevent_destroy` 추가** (01번 C1/C2) — 프로덕션 인프라 보호
2. **ApplicationSet YAML 들여쓰기 수정** (02번 C1) — 앱 배포 정상화
3. **OPA 레지스트리 서브도메인 우회 패치** (04번 C1) — 정책 실효성
4. **OPA 테스트 파일 작성** (04번 H1) — CI 실효성
5. **Cosign 공개키 교체** (04번 C4) — 이미지 서명 검증

---

## 의존성

- **상위**: `../AGENTS.md`, `../README.md`
- **관련**: `../ARCHITECTURE.md`, `../guides/`, `../runbooks/`
- **참고**: `../../CLAUDE.md` (보안 정책), `../../.github/workflows/` (CI/CD)

---

## 리뷰 방법론

### 도메인 분리
각 문서(01~06)는 단일 도메인에 집중하여 깊이 있는 분석을 제공합니다.

### 학습 포인트 우선
단순 버그 나열이 아닌 "이 이슈가 어떤 더 큰 문제를 야기하는가"를 설명합니다.

### 일괄 수정 추적
리뷰 #7에서 발견된 14건을 `07-code-review-fixes.md`에 일괄 기록하여 수정 이력을 추적합니다.
