<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# research/ — 기술 조사 및 PoC 결과

**아키텍처 평가, PoC, 버전 검토** 등 기술 연구 결과를 기록한 디렉토리입니다.

---

## 목적

향후 아키텍처 개선, 신규 도구 도입, 버전 업그레이드 결정 시 참고할 수 있는 기술 조사 결과를 보관합니다.

---

## 주요 파일

| 파일 | 주제 | 결론 | 상태 |
|------|------|------|------|
| [`ebpf-dataplane-monitoring.md`](./ebpf-dataplane-monitoring.md) | **eBPF 데이터플레인 모니터링** (Cilium, Falco) | 성능 vs 복잡도 트레이드오프 분석 | 평가 완료 |
| [`tekton-argo-events-poc.md`](./tekton-argo-events-poc.md) | **Tekton + Argo Events PoC** (CI/CD 개선) | 이벤트 기반 파이프라인 가능성 검증 | PoC 완료 |
| [`openbao-version-check.md`](./openbao-version-check.md) | **OpenBao 버전 호환성 검토** (Vault 대체) | 마이그레이션 경로 평가 | 검토 완료 |
| [`incident-gameday-plan.md`](./incident-gameday-plan.md) | **인시던트 게임데이 계획** (재해복구 훈련) | 월 1회 DR 테스트 계획 | 계획 수립 |

---

## 조사 결과 요약

### eBPF 데이터플레인 모니터링
- **조사 대상**: Cilium (네트워크 정책), Falco (위협 탐지)
- **주요 발견**: eBPF 기술로 커널 수준 모니터링 가능하나, 운영 복잡도 증가
- **추천**: 현재는 기존 Istio/Prometheus로 충분하며, 향후 검토

### Tekton + Argo Events PoC
- **조사 대상**: CI/CD 파이프라인 이벤트 기반 트리거
- **주요 발견**: Git Push → Event → Pipeline 자동화 가능
- **추천**: 현재 Makefile + GitHub Actions로 충분하며, 규모 증가 시 도입 검토

### OpenBao 버전 호환성
- **조사 대상**: Vault 오픈소스 대체 가능성
- **주요 발견**: OpenBao 1.16.0+ API 호환성 충분
- **추천**: 라이선스 비용 검토 후 마이그레이션 계획 수립

### 인시던트 게임데이
- **목표**: 월 1회 재해복구 훈련으로 팀 역량 강화
- **범위**: Vault unseal, ArgoCD 복구, DB failover 시뮬레이션
- **일정**: 매월 둘째 주 수요일 14:00~16:00 (한국시간)

---

## AI 에이전트를 위한 가이드

### 이 디렉토리에서 작업할 때

1. **기존 조사 결과 참고**:
   - eBPF 도입 검토 → `ebpf-dataplane-monitoring.md`
   - CI/CD 개선 → `tekton-argo-events-poc.md`
   - Vault 대체 검토 → `openbao-version-check.md`
   - DR 훈련 → `incident-gameday-plan.md`

2. **새 조사 추가 시**:
   - 주제 선택: 신규 도구, 버전 업그레이드, 성능 개선 등
   - 조사 범위 명확히: PoC vs 평가 vs 검토
   - 결론 명시: "도입 추천" / "추가 검토" / "보류"
   - 실행 계획: 도입 시 구체적인 단계

### 문서 작성 형식

```markdown
# 주제명

## 조사 배경
왜 이 주제를 조사하는가?

## 조사 범위
어떤 도구/버전을 평가했는가?

## 주요 발견
핵심 결과는 무엇인가?

## 추천사항
도입/보류/추가검토 중 선택

## 실행 계획 (도입 추천 시)
언제, 누가, 어떻게 도입할 것인가?
```

### 문서 업데이트 시 주의사항

- **객관성**: 개인 의견이 아닌 데이터·검증 결과 기반
- **링크**: 관련 PR, 외부 문서, 벤치마크 결과 링크 포함
- **시간명시**: 조사 수행 일시, 소프트웨어 버전 명시 (기술은 빠르게 변함)
- **새 조사 추가**: 상위 `../AGENTS.md`의 테이블에 행 추가

---

## 의존성

- **상위**: `../AGENTS.md`, `../README.md`
- **관련**: `../architecture/AGENTS.md`, `../guides/AGENTS.md`, `../runbooks/AGENTS.md`
- **결과 활용**: 새로운 조사 결과는 아키텍처 문서 업데이트로 반영

---

## 조사 상태 레이블

| 상태 | 의미 | 추가 액션 |
|------|------|----------|
| **평가 완료** | 기술 평가 완료, 아직 도입 미결정 | 경영진 검토 필요 |
| **PoC 완료** | 개념 증명 완료 | 규모 확대/운영화 검토 |
| **검토 완료** | 호환성/마이그레이션 경로 검증 | 일정 수립 |
| **계획 수립** | 실행 계획 수립 | 팀 교육 및 일정 진행 |
| **진행 중** | 현재 진행 중 | 정기 업데이트 필요 |
