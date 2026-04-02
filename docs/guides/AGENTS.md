<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# guides/ — 주제별 실무 가이드

**문제 해결, 재해복구, 모니터링, 정책 개발** 등 특정 주제에 집중한 실무 가이드 모음입니다.

---

## 목적

개발자와 운영자가 특정 상황에서 빠르게 해결책을 찾고, 단계별 절차를 따를 수 있도록 지원합니다.

---

## 주요 파일

| 파일 | 설명 | 상황 |
|------|------|------|
| [`troubleshooting-guide.md`](./troubleshooting-guide.md) | **오류 카테고리별 진단·해결** | `401 Unauthorized`, `CrashLoopBackOff`, `OutOfSync` 등 발생 |
| [`disaster-recovery-checklist.md`](./disaster-recovery-checklist.md) | **시나리오별 복구 체크리스트** + RTO/RPO | 클러스터 다운, DB 손실, 리전 장애, 보안 침해 |
| [`image-id-guide.md`](./image-id-guide.md) | **SCP VM/SKE 이미지 ID 조회·관리** | VM/클러스터 프로비저닝 전 이미지 ID 필요 |
| [`scp-provider-guide.md`](./scp-provider-guide.md) | **SCP Provider v2 올바른 패턴·제약** | `tofu apply` 오류, 서버 타입 형식, 리소스 설정 문제 |
| [`policy-development-guide.md`](./policy-development-guide.md) | **OPA/Kyverno/Conftest 정책 작성** | 정책 신규 개발, CI 검증 실패 디버깅 |
| [`monitoring-guide.md`](./monitoring-guide.md) | **Prometheus/Grafana/SignOZ 설정** | 모니터링 대시보드, 알림 규칙 설정 |
| [`cicd-guide.md`](./cicd-guide.md) | **CI/CD 파이프라인 운영** | Makefile, GitHub Actions, 배포 프로세스 |

---

## 사용 시나리오별 가이드 선택

| 상황 | 참조 가이드 |
|------|-------------|
| 오류 메시지 `401 Unauthorized`, `403 Forbidden`, `429 Too Many Requests` | [`troubleshooting-guide.md`](./troubleshooting-guide.md) |
| ArgoCD `OutOfSync`, `CrashLoopBackOff`, `ImagePullBackOff` | [`troubleshooting-guide.md`](./troubleshooting-guide.md) |
| `tofu apply` 에서 `400 Bad Request`, `DEPLOYING` 충돌 | [`scp-provider-guide.md`](./scp-provider-guide.md) |
| SCP 서버 타입, 서브넷 type, boot_volume 크기 오류 | [`scp-provider-guide.md`](./scp-provider-guide.md) |
| 클러스터 다운, DB 손실, 리전 장애, 보안 침해 | [`disaster-recovery-checklist.md`](./disaster-recovery-checklist.md) |
| VM 또는 SKE 클러스터 프로비저닝 시 이미지 ID 필요 | [`image-id-guide.md`](./image-id-guide.md) |
| OPA/Kyverno/Conftest 정책 신규 작성 | [`policy-development-guide.md`](./policy-development-guide.md) |
| CI 정책 검증 실패 원인 파악 | [`policy-development-guide.md`](./policy-development-guide.md) |
| Prometheus/Grafana 알림 설정 | [`monitoring-guide.md`](./monitoring-guide.md) |
| SignOZ 대시보드 구성, SLA 추적 | [`monitoring-guide.md`](./monitoring-guide.md) |
| `make` 명령 실행, 배포 프로세스 이해 | [`cicd-guide.md`](./cicd-guide.md) |

---

## AI 에이전트를 위한 가이드

### 이 디렉토리에서 작업할 때

1. **상황 파악 후 맞는 가이드 선택**:
   - 오류/장애 → `troubleshooting-guide.md`
   - 인프라 문제 → `scp-provider-guide.md`
   - 대형 장애 → `disaster-recovery-checklist.md`
   - 이미지 관련 → `image-id-guide.md`
   - 정책 관련 → `policy-development-guide.md`
   - 모니터링 → `monitoring-guide.md`
   - 배포/자동화 → `cicd-guide.md`

2. **문서 작성/수정 시**:
   - **단계별 절차**: 1→2→3 순서 명확히
   - **커맨드 테스트**: 모든 예제 명령어 검증 필요
   - **링크 포함**: 관련 runbooks, troubleshooting 가이드로의 링크
   - **주의사항**: 주의·경고 섹션에 실패 시나리오 기록

### 문서 업데이트 시 주의사항

- `README.md` 및 상위 `../AGENTS.md`에 새 가이드 링크 추가
- 모든 `make` 명령은 `/usr/bin/make` 또는 `tofu` 직접 호출로 테스트
- 환경 변수 사용 예시 (예: `SCP_TF_ACCESS_KEY`) 포함 가능, 실제 값은 금지
- 스크린샷/예제 응답: 민감 정보(IP, ID) 마스킹 필수

---

## 의존성

- **상위**: `../AGENTS.md`, `../README.md`, `../operator-guide.md`
- **관련**: `../ARCHITECTURE.md`, `../NETWORK.md`, `../SECURITY.md`, `../PROVISIONING.md`
- **하위**: `../runbooks/AGENTS.md` (더 세부 절차)
- **참고**: `../../CLAUDE.md`, `../../Makefile`, `../../.github/workflows/`

---

## runbooks vs guides 차이

| 항목 | guides/ | runbooks/ |
|------|---------|-----------|
| 중심 | **주제·카테고리** (트러블슈팅, DR, 모니터링) | **컴포넌트** (Vault, ArgoCD, DB) |
| 범위 | 광범위한 원인·해결책 | 특정 장애 단계별 절차 |
| 예시 | "Pod가 떠오르지 않는 모든 경우" | "ArgoCD 손실 시 복구" |
