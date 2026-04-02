# 인시던트 대응 흐름도

> 작성일: 2026-03-10

---

## 목차

1. [전체 인시던트 대응 흐름](#1-전체-인시던트-대응-흐름)
2. [Alert 에스컬레이션 매트릭스](#2-alert-에스컬레이션-매트릭스)
3. [역할별 대응 절차](#3-역할별-대응-절차)
4. [포스트모텀 프로세스](#4-포스트모텀-프로세스)

---

## 1. 전체 인시던트 대응 흐름

### 1.1 인시던트 라이프사이클

```mermaid
flowchart TD
    MON["모니터링 시스템\n(SigNoz / Prometheus)"] -->|"임계값 초과"| ALERT["Alert 발생"]
    ALERT --> AM["AlertManager\n(심각도 분류)"]

    AM -->|"Critical/High"| PD["PagerDuty\n(즉시 호출)"]
    AM -->|"Warning"| SLACK["Slack\n#alerts-infra"]
    AM -->|"Info"| SLACK2["Slack\n#alerts-info"]

    PD -->|"5분 내 미응답"| ESC1["에스컬레이션 L1\n(백업 On-call)"]
    ESC1 -->|"15분 내 미응답"| ESC2["에스컬레이션 L2\n(팀 리드)"]
    ESC2 -->|"30분 내 미응답"| ESC3["에스컬레이션 L3\n(CTO / 임원)"]

    PD --> ONCALL["On-call Engineer\n인시던트 인지"]
    SLACK --> ONCALL

    ONCALL --> TRIAGE["트리아지\n(5분 이내)"]
    TRIAGE --> SEV{심각도 판단}

    SEV -->|"SEV-1 (서비스 전체 중단)"| WAR_ROOM["War Room 개설\n(Slack 채널 생성)"]
    SEV -->|"SEV-2 (주요 기능 장애)"| IC["Incident Commander\n지정"]
    SEV -->|"SEV-3 (부분 장애)"| SOLO["단독 대응\n(Runbook 참조)"]
    SEV -->|"SEV-4 (경미)"| TICKET["티켓 등록\n정규 시간 처리"]

    WAR_ROOM --> IC
    IC --> RUNBOOK["Runbook 참조\ndocs/runbooks/"]

    RUNBOOK --> DIAG["진단\n(15분 이내)"]
    DIAG --> FIX["복구 조치"]
    FIX --> VERIFY["복구 검증"]
    VERIFY --> RES{복구 완료?}
    RES -->|"예"| RESOLVE["인시던트 종료\n상태 업데이트"]
    RES -->|"아니오"| ALT["대안 조치\n(롤백 / 임시 우회)"]
    ALT --> FIX

    RESOLVE --> PMT["포스트모텀 작성\n(24시간 이내)"]
    PMT --> ACTION["개선 조치 등록\n(Jira/GitLab 이슈)"]
    ACTION --> CLOSE["인시던트 완전 종료"]
```

### 1.2 심각도 정의

| 심각도 | 설명 | 응답 시간 | RTO 목표 | 예시 |
|--------|------|---------|---------|------|
| **SEV-1** | 서비스 전체 중단, 모든 사용자 영향 | 5분 이내 | 60분 | K8s 클러스터 전체 장애 |
| **SEV-2** | 주요 기능 장애, 다수 사용자 영향 | 15분 이내 | 120분 | Argo CD 동기화 불가 |
| **SEV-3** | 부분 기능 장애, 일부 사용자 영향 | 30분 이내 | 4시간 | 단일 앱 배포 실패 |
| **SEV-4** | 경미한 장애, 성능 저하 | 다음 업무일 | — | 알림 오탐, 로그 지연 |

---

## 2. Alert 에스컬레이션 매트릭스

```mermaid
graph TD
    subgraph SOURCES["모니터링 소스"]
        SIGNOZ["SigNoz\n(APM)"]
        PROM["Prometheus\n(메트릭)"]
        ARGOCD_MON["Argo CD\n(GitOps 상태)"]
        KYVERNO_MON["Kyverno\n(정책 위반)"]
    end

    subgraph ROUTING["Alert 라우팅"]
        AM2["AlertManager"]
        SIGNOZ --> AM2
        PROM --> AM2
        ARGOCD_MON --> AM2
        KYVERNO_MON --> AM2
    end

    subgraph NOTIFY["알림 채널"]
        AM2 -->|"SEV-1,2"| PD2["PagerDuty"]
        AM2 -->|"SEV-2,3"| SLACK3["Slack #alerts-infra"]
        AM2 -->|"SEV-3,4"| SLACK4["Slack #alerts-info"]
        AM2 -->|"보안 이벤트"| SEC_SLACK["Slack #security-alerts"]
    end

    subgraph ONCALL_FLOW["On-call 에스컬레이션"]
        PD2 -->|"5분"| L1["L1: On-call"]
        L1 -->|"15분 미응답"| L2["L2: 백업 On-call"]
        L2 -->|"15분 미응답"| L3["L3: 팀 리드"]
        L3 -->|"15분 미응답"| L4["L4: 임원"]
    end
```

### 2.1 주요 Alert 규칙

| Alert 이름 | 조건 | 심각도 | 채널 |
|-----------|------|--------|------|
| `ArgoCD_AppNotSynced` | Argo CD 앱 15분 이상 OutOfSync | SEV-2 | PagerDuty + Slack |
| `OpenBao_Sealed` | OpenBao Sealed = true | SEV-1 | PagerDuty |
| `NodeNotReady` | 노드 NotReady 5분 이상 | SEV-2 | PagerDuty + Slack |
| `PodCrashLoopBackOff` | CrashLoopBackOff 3회 이상 | SEV-3 | Slack |
| `HighCPU` | CPU 90% 이상 10분 지속 | SEV-3 | Slack |
| `TFStateDrift` | IaC 드리프트 감지 | SEV-3 | Slack |
| `PolicyViolation` | Kyverno enforce 위반 | SEV-2 | Slack #security-alerts |
| `CertExpiringSoon` | TLS 인증서 7일 미만 | SEV-3 | Slack |

---

## 3. 역할별 대응 절차

### 3.1 On-call Engineer 절차

```mermaid
sequenceDiagram
    actor OC as On-call Engineer
    participant PD3 as PagerDuty
    participant SLACK5 as Slack War Room
    participant SYS as 시스템

    PD3->>OC: 인시던트 호출
    OC->>PD3: Acknowledge (5분 이내)
    OC->>SLACK5: War Room 참여 또는 생성
    OC->>SYS: kubectl / Argo CD 상태 확인
    Note over OC,SYS: Runbook 참조하여 진단
    OC->>SLACK5: 초기 상황 공유 (원인 추정)
    OC->>SYS: 복구 조치 실행
    OC->>SYS: 복구 검증
    OC->>SLACK5: 복구 완료 또는 에스컬레이션 선언
    OC->>PD3: 인시던트 Resolve
```

### 3.2 Incident Commander 절차 (SEV-1/2)

```mermaid
flowchart LR
    IC2["Incident Commander"] --> A2["War Room 개설\n(Slack 채널명: inc-YYYYMMDD-SEV1)"]
    A2 --> B2["상황 브리핑\n(5분마다 업데이트)"]
    B2 --> C2["역할 배정\n(진단/복구/커뮤니케이션)"]
    C2 --> D2["이해관계자 통보\n(비즈니스 팀)"]
    D2 --> E2["복구 완료 판단"]
    E2 --> F2["인시던트 종료 선언\n포스트모텀 담당자 지정"]
```

### 3.3 커뮤니케이션 템플릿

**초기 알림** (인시던트 인지 후 10분 이내):
```
[인시던트 #NNN - SEV-X] {서비스명} {장애 설명}
- 감지 시각: YYYY-MM-DD HH:MM KST
- 영향 범위: {영향받는 서비스/사용자}
- 현재 상태: 진단 중
- 담당: {On-call 이름}
- War Room: #inc-YYYYMMDD-SEVX
```

**상태 업데이트** (15분마다):
```
[업데이트 - HH:MM] 인시던트 #NNN
- 원인: {원인 파악 내용}
- 조치 중: {현재 진행 중인 조치}
- 예상 복구: HH:MM KST
```

**복구 완료 알림**:
```
[복구 완료 - HH:MM] 인시던트 #NNN
- 복구 시각: YYYY-MM-DD HH:MM KST
- 총 소요 시간: XX분
- 복구 조치: {조치 요약}
- 포스트모텀: {링크}
```

---

## 4. 포스트모텀 프로세스

### 4.1 포스트모텀 흐름

```mermaid
flowchart LR
    INC["인시던트 종료"] -->|"24시간 이내"| DRAFT["포스트모텀 초안 작성\n(담당 On-call)"]
    DRAFT -->|"48시간 이내"| REVIEW["팀 리뷰\n(비난 없는 문화)"]
    REVIEW --> ACTION2["개선 조치 정의\n(Owner + 마감일)"]
    ACTION2 --> TRACK["GitLab 이슈 등록\n진행 추적"]
    TRACK --> CLOSE2["포스트모텀 완료"]
    CLOSE2 --> SHARE["전체 공유\n(Slack #postmortem)"]
```

### 4.2 포스트모텀 문서 구조

```markdown
# 포스트모텀: {인시던트 제목}
날짜: YYYY-MM-DD | 심각도: SEV-X | 작성자: {이름}

## 요약
{3줄 이내 인시던트 요약}

## 타임라인
| 시각(KST) | 이벤트 |
|-----------|--------|
| HH:MM | Alert 발생 |
| HH:MM | On-call 인지 |
| HH:MM | 복구 완료 |

## 루트 코즈 분석
{5 Whys 또는 Fishbone}

## 실제 vs 목표 RTO
- 목표 RTO: XX분
- 실제 소요: XX분

## Runbook 갭
{Runbook에서 부족했던 부분}

## 개선 조치
| 조치 | Owner | 마감일 | 상태 |
|------|-------|--------|------|
| ... | ... | ... | 🔄 |
```

### 4.3 포스트모텀 저장 위치

```
docs/runbooks/postmortem/
├── YYYY-MM-DD-{incident-title}.md
├── 2026-04-15-argocd-crashloop.md
└── 2026-05-20-openbao-seal.md
```

---

## 관련 문서

- [docs/runbooks/](../runbooks/) — 운영 Runbook (시스템별 복구 절차)
- [docs/SECURITY.md](../SECURITY.md) — 보안 인시던트 대응
- [docs/operator-guide.md](../operator-guide.md) — 운영 절차 상세
- [docs/research/incident-gameday-plan.md](../research/incident-gameday-plan.md) — GameDay 훈련 계획
