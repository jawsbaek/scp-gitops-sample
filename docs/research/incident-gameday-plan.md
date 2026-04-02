# Incident GameDay 계획

> 작성일: 2026-03-10 | 대상 환경: SCP kr-west1 (dev/staging/prod)

---

## 목차

1. [GameDay 개요](#1-gameday-개요)
2. [시나리오 1: Argo CD 장애](#2-시나리오-1-argo-cd-장애)
3. [시나리오 2: OpenBao Seal 상태](#3-시나리오-2-openbao-seal-상태)
4. [시나리오 3: SKE 클러스터 노드 장애](#4-시나리오-3-ske-클러스터-노드-장애)
5. [일정 계획 (2026-Q2 기준)](#5-일정-계획-2026-q2-기준)
6. [GameDay 운영 절차](#6-gameday-운영-절차)

---

## 1. GameDay 개요

### 1.1 목적

GameDay는 실제 장애를 시뮬레이션하여 팀의 대응 능력, 문서화된 Runbook의 유효성,
그리고 시스템의 복원력을 검증하는 실전 훈련입니다.

### 1.2 원칙

```
1. 안전한 환경에서 먼저 (dev → staging → prod 순서)
2. 블라스트 반경 최소화 (격리된 네임스페이스 또는 dev 환경만)
3. 관찰자 지정 (On-call 아닌 팀원 1명이 기록 담당)
4. 포스트모텀 필수 (24시간 내 작성)
5. Runbook 갭 발견 즉시 수정
```

### 1.3 참여 역할

| 역할 | 인원 | 역할 설명 |
|------|------|---------|
| **Incident Commander** | 1명 | 전체 대응 조율, 에스컬레이션 결정 |
| **On-call Engineer** | 2명 | 실제 복구 작업 수행 |
| **Observer/Recorder** | 1명 | 타임라인 기록, 갭 분석 |
| **GameDay Facilitator** | 1명 | 장애 주입, 시나리오 컨트롤 |

---

## 2. 시나리오 1: Argo CD 장애

### 2.1 시나리오 설명

**장애 유형**: Argo CD Application Controller Pod CrashLoopBackOff + GitLab 접근 불가 동시 발생

**장애 주입 방법**:
```bash
# 1. Argo CD Application Controller 강제 종료
kubectl -n argocd delete pod -l app.kubernetes.io/name=argocd-application-controller

# 2. GitLab 연결 차단 시뮬레이션 (NetworkPolicy 임시 적용)
kubectl apply -f gameday/scenarios/scenario-01-argocd/block-gitlab-netpol.yaml
```

### 2.2 영향 범위

```mermaid
graph TD
    ARGOCD_FAIL["Argo CD\n장애"] --> NO_SYNC["GitOps 동기화\n중단"]
    NO_SYNC --> EXISTING["기존 배포 앱\n정상 운영 유지"]
    NO_SYNC --> NEW["신규 배포/변경\n불가"]
    NEW --> OPS_BLOCK["운영팀\n핫픽스 불가"]
```

### 2.3 예상 복구 시간 (RTO)

| 단계 | 작업 | 예상 시간 |
|------|------|---------|
| 감지 | AlertManager → Slack 알림 | 0~5분 |
| 진단 | Pod 상태 확인, 로그 분석 | 5~15분 |
| 복구 | Pod 재시작 또는 재배포 | 5~10분 |
| 검증 | GitOps Sync 재개 확인 | 5분 |
| **총 RTO** | | **~35분** |

**목표 RTO**: 30분 이내

### 2.4 대응 절차 (Runbook 요약)

```mermaid
flowchart TD
    A["Alert: Argo CD Down"] --> B["kubectl -n argocd get pods 확인"]
    B --> C{Pod 상태?}
    C -->|"CrashLoopBackOff"| D["kubectl -n argocd logs 확인\n→ OOM or ConfigError"]
    C -->|"Pending"| E["노드 리소스 확인\nkubectl describe pod"]
    D --> F{"오류 원인?"}
    F -->|"OOM"| G["리소스 제한 임시 증가\nkubectl -n argocd edit deploy"]
    F -->|"Config"| H["argocd-cm ConfigMap 확인\nkubectl -n argocd get cm"]
    G --> I["Pod 재시작 확인"]
    H --> I
    I --> J{"GitLab 연결?"}
    J -->|"연결 불가"| K["Squid 프록시 확인\nSquid 재시작 검토"]
    J -->|"연결 정상"| L["Argo CD Sync 재실행\nargocd app sync --all"]
    K --> L
    L --> M["모든 앱 Synced 확인\n포스트모텀 작성"]
```

### 2.5 성공 기준

- [ ] Argo CD Application Controller 정상 실행 확인
- [ ] 모든 Argo CD Application `Synced + Healthy` 상태
- [ ] GitLab 연결 재개 확인
- [ ] 타임라인 기록 완료

---

## 3. 시나리오 2: OpenBao Seal 상태

### 3.1 시나리오 설명

**장애 유형**: OpenBao 클러스터 전체 Seal 상태 전환 (SCP KMS Auto-Unseal 실패)

**장애 주입 방법**:
```bash
# SCP KMS 연결 차단 시뮬레이션
kubectl apply -f gameday/scenarios/scenario-02-openbao/block-kms-netpol.yaml

# OpenBao 강제 seal (테스트 환경에서만)
kubectl -n openbao exec -it openbao-0 -- bao operator seal
```

### 3.2 영향 범위

```mermaid
graph TD
    BAO_SEAL["OpenBao\nSealed"] --> ESO["External Secrets\n비밀 갱신 실패"]
    ESO --> APP_SECRET["앱 시크릿\n만료 시작 (24h 이내)"]
    BAO_SEAL --> AUTH_FAIL["K8s Auth\n신규 토큰 발급 불가"]
    AUTH_FAIL --> NEW_POD["신규 Pod 시작 시\n환경변수 주입 실패"]
```

### 3.3 예상 복구 시간 (RTO)

| 단계 | 작업 | 예상 시간 |
|------|------|---------|
| 감지 | OpenBao Prometheus Alert → Slack | 0~3분 |
| 원인 분석 | KMS 연결 상태 확인 | 5~10분 |
| KMS 복구 | SCP KMS 재연결 또는 수동 언실 | 10~20분 |
| 검증 | External Secrets Sync 확인 | 5~10분 |
| **총 RTO** | | **~43분** |

**목표 RTO**: 45분 이내

### 3.4 대응 절차 (Runbook 요약)

```mermaid
flowchart TD
    A["Alert: OpenBao Sealed"] --> B["bao status 확인\nkubectl -n openbao exec"]
    B --> C{Seal 원인?}
    C -->|"KMS 연결 실패"| D["SCP KMS 엔드포인트 확인\nSquid 프록시 → KMS 경로"]
    C -->|"Raft 쿼럼 손실"| E["bao operator raft list-peers\n살아있는 노드 확인"]
    D --> F{"KMS 복구 가능?"}
    F -->|"예"| G["KMS 연결 복구\n→ Auto-Unseal 재시도"]
    F -->|"아니오 (긴급)"| H["수동 언실\nbao operator unseal <key>"]
    E --> I["Raft 클러스터 재구성\nbao operator raft join"]
    G --> J["bao status → Unsealed 확인"]
    H --> J
    I --> J
    J --> K["External Secrets Refresh\nkubectl -n app annotate es --all"]
    K --> L["앱 Pod 재시작 (필요 시)\n포스트모텀 작성"]
```

### 3.5 성공 기준

- [ ] `bao status` → `Sealed: false` 확인
- [ ] Raft 클러스터 3/3 노드 정상
- [ ] External Secrets Operator 모든 `ExternalSecret` Synced
- [ ] 앱 Pod 시크릿 정상 마운트 확인

---

## 4. 시나리오 3: SKE 클러스터 노드 장애

### 4.1 시나리오 설명

**장애 유형**: SKE 워커 노드 풀 중 `app` 노드 풀 전체 장애 (2/2 노드 동시 NotReady)

**장애 주입 방법**:
```bash
# 노드 drain + cordon (실제 노드 종료 시뮬레이션)
kubectl drain scp-ske-node-app-1 --ignore-daemonsets --delete-emptydir-data --force
kubectl drain scp-ske-node-app-2 --ignore-daemonsets --delete-emptydir-data --force

# 또는 SCP 콘솔에서 노드 Stopped 상태로 변경
```

### 4.2 영향 범위

```mermaid
graph TD
    APP_NODE_FAIL["app 노드 풀\n전체 NotReady"] --> EVICT["앱 Pod\nEviction 시작"]
    EVICT --> PENDING["Pod Pending\n(system 노드로 이동 불가 — taint)"]
    PENDING --> APP_DOWN["앱 서비스\n응답 불가"]
    APP_NODE_FAIL --> PDB["PodDisruptionBudget\n위반 가능성"]
```

### 4.3 예상 복구 시간 (RTO)

| 단계 | 작업 | 예상 시간 |
|------|------|---------|
| 감지 | 노드 NotReady Alert | 0~5분 |
| 원인 분석 | SCP 콘솔 노드 상태 확인 | 5~10분 |
| 노드 복구 | SCP 콘솔 노드 재시작 또는 신규 노드 추가 | 10~20분 |
| Pod 재스케줄링 | K8s 자동 재스케줄 + 확인 | 5~10분 |
| 서비스 검증 | Health Check 엔드포인트 확인 | 5분 |
| **총 RTO** | | **~50분** |

**목표 RTO**: 60분 이내

### 4.4 대응 절차 (Runbook 요약)

```mermaid
flowchart TD
    A["Alert: Node NotReady"] --> B["kubectl get nodes 확인\n영향 노드 식별"]
    B --> C{노드 수 확인?}
    C -->|"1개"| D["단일 노드 장애\nkubectl drain → SCP 콘솔 재시작"]
    C -->|"전체 풀"| E["다중 노드 장애\nSCP 콘솔 노드 풀 상태 확인"]
    D --> G["노드 복구 후\nkubectl uncordon"]
    E --> F{"SCP 인프라 원인?"}
    F -->|"예 (SCP 장애)"| H["SCP 지원팀 연락\n임시: system 노드 taint 완화 검토"]
    F -->|"아니오"| I["SCP 콘솔 노드\n수동 재시작"]
    H --> J["임시 Pod 재배치\nkubectl taint node --remove..."]
    I --> G
    G --> K["노드 Ready 확인\nPod 재스케줄 확인"]
    J --> K
    K --> L["서비스 Health Check\n포스트모텀 작성"]
```

### 4.5 성공 기준

- [ ] 모든 노드 `Ready` 상태 복원
- [ ] `app` 노드 풀 Pod 모두 `Running` 상태
- [ ] PodDisruptionBudget 위반 없음
- [ ] 서비스 엔드포인트 200 응답 확인

---

## 5. 일정 계획 (2026-Q2 기준)

### 5.1 월별 GameDay 일정

| 월 | 시나리오 | 대상 환경 | 예상 소요 시간 |
|----|---------|---------|-------------|
| **2026-04** | 시나리오 1 (Argo CD 장애) | dev | 2시간 |
| **2026-05** | 시나리오 2 (OpenBao Seal) | dev | 2시간 |
| **2026-06** | 시나리오 3 (노드 장애) | staging | 3시간 |

> 매월 마지막 수요일 오후 2시 (KST) 진행 예정

### 5.2 2026-Q3 이후 계획

| 분기 | 확장 방향 |
|------|---------|
| Q3 | 복합 장애 시나리오 (2개 동시 발생) |
| Q4 | staging → prod 환경으로 확대 |
| 2027-Q1 | 외부 감사 동반 GameDay |

---

## 6. GameDay 운영 절차

### 6.1 사전 준비 체크리스트 (D-7)

- [ ] 참여자 역할 배정 완료
- [ ] 시나리오 문서 배포 (Facilitator만 열람)
- [ ] SCP 콘솔 접근 권한 확인
- [ ] 장애 주입 스크립트 dev 환경 사전 검증
- [ ] Slack 채널 `#gameday-YYYY-MM` 생성
- [ ] Runbook 문서 최신 버전 확인

### 6.2 당일 진행 순서

```
14:00 — 킥오프 (목표, 역할, 안전 기준 공유)
14:10 — 장애 주입 시작 (Facilitator 실행)
14:10~15:30 — 대응 및 복구 실전 진행
15:30 — 장애 주입 해제 (복구 안 되면 Facilitator 강제 해제)
15:30~16:00 — 즉각 회고 (Hot Wash-up)
```

### 6.3 포스트모텀 작성 기준

- **작성 시한**: GameDay 후 24시간 이내
- **작성 위치**: `docs/runbooks/postmortem/YYYY-MM-DD-gameday-<시나리오번호>.md`
- **필수 항목**: 타임라인, 루트코즈, 실제 RTO vs 목표 RTO, Runbook 갭, 개선 조치

### 6.4 KPI 추적

| KPI | 목표 | 측정 방법 |
|-----|------|---------|
| 평균 감지 시간 (MTTD) | < 5분 | Alert 발생 ~ On-call 인지 |
| 평균 복구 시간 (MTTR) | < 60분 | 장애 주입 ~ 서비스 정상화 |
| Runbook 활용률 | 100% | 복구 중 Runbook 참조 여부 |
| 포스트모텀 완료율 | 100% | 24h 이내 작성 |

---

## 관련 문서

- [docs/runbooks/](../runbooks/) — 운영 Runbook
- [docs/SECURITY.md](../SECURITY.md) — 인시던트 대응 보안 정책
- [docs/operator-guide.md](../operator-guide.md) — 운영 절차 상세
- [docs/architecture/incident-response-flow.md](../architecture/incident-response-flow.md) — 인시던트 대응 흐름도
