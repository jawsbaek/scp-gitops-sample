<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# runbooks/ — 컴포넌트별 장애 대응 런북

특정 **인프라 컴포넌트**의 장애 시 **단계별 복구 절차**를 기록한 디렉토리입니다.

---

## 목적

인시던트 발생 시 신속한 대응을 위해 각 컴포넌트별 복구 절차를 표준화하고, RTO(복구 시간 목표)를 단축합니다.

---

## 주요 파일

| 파일 | 컴포넌트 | 대응 절차 | RTO |
|------|---------|---------|-----|
| [`vault-unseal.md`](./vault-unseal.md) | **Vault (시크릿 관리)** | Vault 잠금 해제, 마스터 키 재구성 | 15~30분 |
| [`argocd-disaster-recovery.md`](./argocd-disaster-recovery.md) | **ArgoCD (GitOps 컨트롤러)** | 상태 복구, 리포지토리 재동기화 | 30~60분 |
| [`cluster-recovery.md`](./cluster-recovery.md) | **SKE Kubernetes 클러스터** | 노드 복구, Pod 재배포, etcd 복구 | 1~2시간 |
| [`database-failover.md`](./database-failover.md) | **PostgreSQL/MySQL DBaaS** | 리플리카 승격, 데이터 검증 | 5~15분 |
| [`certificate-rotation.md`](./certificate-rotation.md) | **TLS 인증서 갱신** | 인증서 업데이트, 앱 재배포 | 30분 |

---

## 상황별 런북 선택

| 증상 | 참조 런북 |
|------|-----------|
| Vault가 Sealed 상태 (시크릿 접근 불가) | [`vault-unseal.md`](./vault-unseal.md) |
| ArgoCD 손실 또는 데이터 손상 (배포 불가) | [`argocd-disaster-recovery.md`](./argocd-disaster-recovery.md) |
| Kubernetes 클러스터 전체 다운 | [`cluster-recovery.md`](./cluster-recovery.md) |
| DB 접근 불가, 리플리카 장애 | [`database-failover.md`](./database-failover.md) |
| HTTPS 인증서 만료 임박 또는 만료됨 | [`certificate-rotation.md`](./certificate-rotation.md) |

---

## AI 에이전트를 위한 가이드

### 이 디렉토리에서 작업할 때

1. **인시던트 분류 후 맞는 런북 선택**:
   - Vault 관련 → `vault-unseal.md`
   - GitOps/배포 문제 → `argocd-disaster-recovery.md`
   - 클러스터 전체 다운 → `cluster-recovery.md`
   - DB 접근 문제 → `database-failover.md`
   - 인증서 이슈 → `certificate-rotation.md`

2. **문서 작성/수정 시**:
   - **단계 명확화**: 각 단계에 1~2초 예상 소요 시간 표기
   - **체크포인트**: 각 단계 후 성공 여부 확인 방법 기록
   - **롤백 계획**: 단계별 롤백 방법 포함
   - **사전 확인사항**: 운영자가 사전에 준비할 사항 명시

3. **코드/커맨드**:
   - 모든 커맨드 `tofu`, `/usr/bin/make`, `kubectl` 등으로 표기
   - 환경 변수 사용 시 설명 포함 (예: `$VAULT_ADDR`)
   - 스크린샷/로그: 민감 정보(토큰, API 키) 마스킹 필수

### 문서 업데이트 시 주의사항

- **새 런북 추가**: `../AGENTS.md` 파일에 테이블 행 추가
- **순서 보존**: "전제 조건" → "절차" → "검증" → "롤백"
- **테스트 필수**: 문서 완성 후 테스트 환경에서 한 번 이상 실행
- **모니터링 지표**: 각 단계 후 메트릭 확인 방법 포함 (예: `kubectl get nodes`)

---

## 의존성

- **상위**: `../AGENTS.md`, `../README.md`
- **관련**: `../guides/disaster-recovery-checklist.md`, `../guides/troubleshooting-guide.md`
- **참고**: `../ARCHITECTURE.md`, `../architecture/incident-response-flow.md`

---

## guides vs runbooks 비교

| 항목 | runbooks/ | guides/ |
|------|-----------|---------|
| 범위 | **특정 컴포넌트** 단 1개 | **광범위한 주제** |
| 예시 | "Vault 복구" (Vault만) | "시크릿 관리 문제 해결" (Vault, 인증서, 설정 등) |
| 사용 시기 | 명확한 **컴포넌트 장애** 발생 | 원인 불명확, **문제 분류 필요** |
