# SCP SKE 노드 풀 설계 (워크로드 기반)

> **최종 업데이트**: 2026-03-09
> **참조 파일**: `environments/{dev,staging,prod}.tfvars`
>
> **관련 문서**: 서비스별 CPU/메모리 요구사항 상세 → [`docs/cluster-load-design.md`](./cluster-load-design.md)

---

## 워크로드 개요

각 환경의 SKE 클러스터(K8s v1.32.8)에 설치되는 주요 워크로드:

| 워크로드 | 종류 | 리소스 특성 |
|----------|------|------------|
| **ArgoCD** | GitOps 컨트롤러 | CPU/메모리 중간, 상시 실행 |
| **OpenBao** | 시크릿 관리 (Vault 호환) | 메모리 중간, 고가용성 필요 |
| **CNPG PostgreSQL** | K8s 네이티브 DB | 메모리/디스크 I/O 높음 |
| **ClickHouse + SigNoz** | 관측성 플랫폼 | CPU/디스크 I/O 매우 높음 |
| **LangGraph AI Agent** | AI 에이전트 워크플로우 | CPU/메모리 높음, 버스티 |
| **Umami** | 웹 애널리틱스 | 경량, 상시 실행 |

---

## 환경별 노드 풀 설계

### DEV 환경

> 단일 AZ (`kr-west1a`), HA 비활성화, 비용 절감 구성

| pool명 | spec | node_count | min/max | 담당 워크로드 | taint |
|--------|------|-----------|---------|-------------|-------|
| `system-pool` | s1v8m16 (8vC/16GB) | 1 | - (오토스케일 없음) | ArgoCD, OpenBao, Umami, CNPG Operator, cert-manager, ESO | `node-role=system:NoSchedule` |
| `app-pool` | s1v8m16 (8vC/16GB) | 1 | 1 / 4 | CNPG PostgreSQL (3 클러스터), iTop, Umami, LangGraph Agent | 없음 (기본 풀) |
| `signoz-pool` | s1v8m16 (8vC/16GB) | 1 | - (오토스케일 없음) | ClickHouse, SigNoz, OTel Collector | `workload-type=monitoring:NoSchedule` |

> **참고**: dev에는 `ai-pool` 없음. LangGraph는 `app-pool`에 배치 (toleration 불필요, nodeSelector만 사용).

#### DEV system-pool 상세

**권장 사용 사례**
- ArgoCD 컨트롤러/서버/repo-server: GitOps 동기화 및 UI
- OpenBao (standalone, Shamir unseal): 시크릿 관리
- CNPG Operator: PostgreSQL 클러스터 컨트롤러
- cert-manager: TLS 인증서 자동 갱신
- External Secrets Operator (ESO): OpenBao 연동 시크릿 동기화
- Registry Mirror DaemonSet: registry.example.com 미러 캐시

**제약사항**
- `node-role=system:NoSchedule` taint로 앱 워크로드 스케줄 차단
- 오토스케일 비활성 — 노드 장애 시 수동 복구 필요 (dev 비용 절감 정책)
- dev 단일 노드이므로 컨트롤 플레인 컴포넌트 재기동 시 잠깐의 다운타임 허용

#### DEV app-pool 상세

**권장 사용 사례**
- CNPG PostgreSQL 클러스터 3개 (itop-db, umami-db, langraph-agent-db+pgvector)
- iTop (PHP 앱), Umami (Next.js 앱): 애플리케이션 레이어
- LangGraph API (FastAPI), LangGraph Worker, LangGraph CronJob Scheduler

**오토스케일링 정책 (dev)**
- 트리거 조건: 노드 CPU 사용률 > 70% 또는 메모리 사용률 > 80% 지속 3분
- 스케일 아웃: 현재 노드 수 + 1 (최대 4노드까지)
- 스케일 인: CPU < 30% + 메모리 < 40% 지속 10분 후 노드 1개씩 축소
- 쿨다운: 스케일 아웃 후 5분, 스케일 인 후 10분 대기
- PodDisruptionBudget: CNPG 클러스터별 minAvailable=1 설정 권장

**제약사항**
- LangGraph Worker 확장 시 pgvector DB 연결 수 증가 주의 (max_connections 기본 100)
- CNPG 스탠바이 레플리카 없음 (dev) — 노드 교체 시 DB 재기동 발생 가능
- dev max=4 노드 초과 불가; 장기 부하 테스트는 staging에서 수행

#### DEV signoz-pool 상세

**권장 사용 사례**
- ClickHouse: 관측성 원시 데이터 저장 (50Gi PVC, dev 축소 구성)
- SigNoz UI + API: 메트릭/트레이스/로그 시각화
- OTel Collector: OTLP gRPC(4317)/HTTP(4318) 수신 후 ClickHouse 적재

**제약사항**
- `workload-type=monitoring:NoSchedule` taint로 앱 스케줄 차단
- 오토스케일 비활성 — ClickHouse는 동적 노드 추가/제거 시 데이터 재배치 복잡도 높음
- dev 단일 노드이므로 ClickHouse 재기동 시 관측성 데이터 일시 미수집 발생
- disk_size=104GB: ClickHouse PVC 50Gi + 노드 OS 여유분 확인 필요

---

### STAGING 환경

> 멀티 AZ (`kr-west1a` / `kr-west1b`), HA 활성화, 프로덕션 유사 구성
>
> **AZ 표기 주의**: SCP Provider v3.1.7 기준 `kr-west1a`/`kr-west1b` 형식 사용.
> tfvars에 기재된 `KR-1a`/`KR-1b`는 구형 표기이므로 배포 전 반드시 SCP 콘솔에서 유효한 AZ명을 확인 후 통일 필요.

| pool명 | spec | node_count | min/max | 담당 워크로드 | taint |
|--------|------|-----------|---------|-------------|-------|
| `system-pool` | s1v8m16 (8vC/16GB) | 2 | - (오토스케일 없음) | ArgoCD, OpenBao, Umami, CNPG Operator, cert-manager, ESO | `node-role=system:NoSchedule` |
| `app-pool` | s1v8m16 (8vC/16GB) | 2 | 2 / 6 | CNPG PostgreSQL, 앱 워크로드 | 없음 (기본 풀) |
| `signoz-pool` | s1v8m16 (8vC/16GB) | 1 | - (오토스케일 없음) | ClickHouse, SigNoz, OTel Collector | `workload-type=monitoring:NoSchedule` |
| `ai-pool` | s1v8m16 (8vC/16GB) | 1 | 1 / 4 | LangGraph AI Agent | `workload-type=ai:NoSchedule` |

#### STAGING system-pool 상세

**권장 사용 사례**
- 프로덕션과 동일한 HA 구성 검증 (2노드, 멀티 AZ 분산)
- ArgoCD HA 모드: server 2레플리카, controller 1 (샤딩 준비)
- OpenBao HA 모드 (Raft, 3노드 권장이나 2노드로 quorum 유지)

**오토스케일링 정책**: system-pool은 오토스케일 비활성. 컨트롤 플레인 컴포넌트 특성상 노드 수를 수동으로 관리하여 예측 가능성 확보.

**제약사항**
- 2노드이므로 노드 1개 장애 시 PodAntiAffinity로 인해 재배치 실패 가능 → PDB minAvailable=1 설정 필수
- OpenBao 2노드 Raft 구성은 네트워크 분할(split-brain) 시 quorum 손실 위험 → staging 허용, prod에서는 3노드 이상 필수

#### STAGING app-pool 상세

**권장 사용 사례**
- CNPG PostgreSQL 클러스터 HA (primary + standby 레플리카)
- iTop, Umami: 프로덕션 유사 부하 테스트
- LangGraph Agent: staging에서는 ai-pool로 분리 (격리 검증)

**오토스케일링 정책 (staging)**
- 트리거 조건: 노드 CPU 사용률 > 65% 또는 메모리 사용률 > 75% 지속 3분
- 스케일 아웃: 현재 노드 수 + 1 (최대 6노드까지)
- 스케일 인: CPU < 30% + 메모리 < 40% 지속 15분 후 노드 1개씩 축소
- 쿨다운: 스케일 아웃 후 5분, 스케일 인 후 15분 대기
- 멀티 AZ 분산: 스케일 아웃 시 AZ 균형 유지 (PodAntiAffinity 설정 권장)

**제약사항**
- min=2: CNPG HA (primary + standby)를 위해 최소 2노드 유지 필수
- PodDisruptionBudget: CNPG 클러스터 minAvailable=1, 앱 minAvailable=1

#### STAGING signoz-pool 상세

**권장 사용 사례**
- ClickHouse 단일 노드 (staging 비용 절감)
- 프로덕션 HA(2노드) 전환 전 데이터 스키마 및 설정 검증

**제약사항**
- staging signoz-pool은 단일 노드 구성 — ClickHouse 재기동 시 관측성 데이터 미수집
- s1v16m32 업그레이드 고려 시점: ClickHouse 2노드 HA 구성이 필요한 경우
- 오토스케일 비활성 (ClickHouse 동적 확장 복잡도 이유)

#### STAGING ai-pool 상세

**권장 사용 사례**
- LangGraph AI Agent 격리 실행 (전용 노드풀에서 LLM 추론 부하 격리)
- LangGraph API (FastAPI), LangGraph Worker, 스케줄러 CronJob
- 오토스케일 검증: dev에서 app-pool에 혼재하던 AI 워크로드를 전용 풀에서 스케일 테스트

**오토스케일링 정책 (staging ai-pool)**
- 트리거 조건: 노드 CPU 사용률 > 70% 또는 대기 중인 LangGraph Worker Pod 수 > 2 지속 2분
- 스케일 아웃: 현재 노드 수 + 1 (최대 4노드까지)
- 스케일 인: CPU < 25% + 실행 중인 LangGraph Worker Pod 수 = 0 지속 10분
- 쿨다운: 스케일 아웃 후 3분, 스케일 인 후 10분 대기

**제약사항**
- `workload-type=ai:NoSchedule` taint — LangGraph 외 다른 워크로드 배치 금지
- LLM 추론 워크로드 특성상 버스티한 CPU 사용 → 스케일 아웃 쿨다운을 짧게(3분) 설정
- pgvector DB 연결 수: LangGraph Worker 스케일 아웃 시 max_connections 초과 방지를 위해 PgBouncer 도입 검토

---

### PROD 환경

> 멀티 AZ (`kr-west1a` / `kr-west1b`), HA 활성화, 삭제 방지 활성화
>
> **AZ 표기 주의**: tfvars의 `KR-1a`/`KR-1b`는 구형 표기 — 배포 전 SCP 콘솔 확인 후 `kr-west1a`/`kr-west1b`로 통일 필요.

| pool명 | spec | node_count | min/max | 담당 워크로드 | taint |
|--------|------|-----------|---------|-------------|-------|
| `system-pool` | s1v8m16 (8vC/16GB) | 3 | - (오토스케일 없음) | ArgoCD, OpenBao, Umami, CNPG Operator, cert-manager, ESO | `node-role=system:NoSchedule` |
| `app-pool` | s1v8m16 (8vC/16GB) | 3 | 3 / 10 | CNPG PostgreSQL, 앱 워크로드 | 없음 (기본 풀) |
| `signoz-pool` | s1v8m16 (8vC/16GB) | 2 | - (오토스케일 없음) | ClickHouse, SigNoz, OTel Collector | `workload-type=monitoring:NoSchedule` |
| `ai-pool` | s1v8m16 (8vC/16GB) | 2 | 2 / 8 | LangGraph AI Agent | `workload-type=ai:NoSchedule` |
| `batch-pool` | s1v16m32 (16vC/32GB) | 0 | 0 / 5 | 배치/대용량 처리 (scale-to-zero) | `workload-type=batch:NoSchedule` |

#### PROD system-pool 상세

**권장 사용 사례**
- ArgoCD HA (server 3레플리카, PodAntiAffinity로 AZ 분산)
- OpenBao HA Raft 3노드 (quorum 안전 — 노드 1개 장애 시에도 quorum 유지)
- cert-manager, ESO: HA 레플리카 2개 이상 권장
- CNPG Operator: 단일 레플리카 허용 (Operator 재기동 중에도 기존 DB 클러스터 운영 지속)

**오토스케일링 정책**: system-pool은 오토스케일 비활성. prod에서 컨트롤 플레인 컴포넌트의 자동 확장은 예측 불가능성을 초래하므로 용량 계획으로 고정 관리.

**제약사항**
- `enable_deletion_protection = true` — 노드 풀 삭제 시 SCP 콘솔 또는 Terraform `prevent_destroy` 해제 후 진행
- 3노드 멀티 AZ: 각 AZ에 노드 1~2개 배치, PodAntiAffinity `requiredDuringScheduling` 설정 권장
- prod 노드 스펙 변경(s1v8m16 → 업그레이드)은 롤링 교체 방식 적용 — 사전 용량 여유 확인 필수

#### PROD app-pool 상세

**권장 사용 사례**
- CNPG PostgreSQL HA (primary + 2 standby, 3 AZ 분산)
- iTop, Umami: 프로덕션 트래픽 수용, HPA 적용 권장
- LangGraph Agent: ai-pool 전용 배치

**오토스케일링 정책 (prod)**
- 트리거 조건: 노드 CPU 사용률 > 60% 또는 메모리 사용률 > 70% 지속 5분
- 스케일 아웃: 현재 노드 수 + 1씩 단계적 확장 (최대 10노드)
- 스케일 인: CPU < 30% + 메모리 < 40% 지속 20분 후 노드 1개씩 축소 (데이터 안전성 우선)
- 쿨다운: 스케일 아웃 후 10분, 스케일 인 후 20분 대기
- 멀티 AZ 균형: 스케일 아웃/인 시 AZ별 노드 수 균등 유지
- PDB: CNPG 클러스터 minAvailable=2 (3 replica 기준), 앱 minAvailable=1

**제약사항**
- min=3: CNPG HA 3레플리카 최소 보장을 위한 하한선
- 스케일 인 시 CNPG standby 재배치 발생 — DB 연결 재시도 로직(retry/backoff) 애플리케이션에 필수
- prod 최대 10노드: 비용 상한선. 초과 예상 시 사전 아키텍처 검토 필요

#### PROD signoz-pool 상세

**권장 사용 사례**
- ClickHouse HA 2노드 (ReplicatedMergeTree, ZooKeeper 또는 ClickHouse Keeper)
- SigNoz UI/API HA: 2레플리카 이상 권장
- OTel Collector: DaemonSet 또는 Deployment 2레플리카

**제약사항**
- 오토스케일 비활성 — ClickHouse 노드 추가/제거는 샤드 재배치 계획과 함께 수동 진행
- 2노드 고정 구성: ClickHouse HA용 최소 요건. 트레이스/메트릭 데이터 폭증 시 signoz-pool 노드 수 수동 증설 또는 s1v16m32로 스펙 업그레이드 검토
- PVC: ClickHouse prod PVC는 100Gi 이상 권장 (dev 50Gi 대비 2배)
- `enable_deletion_protection = true` — 노드 풀 삭제 시 ClickHouse 데이터 손실 방지

#### PROD ai-pool 상세

**권장 사용 사례**
- LangGraph AI Agent 전용 격리 풀 (LLM 추론 부하가 앱 워크로드에 영향 차단)
- LangGraph API, Worker, Scheduler: 멀티 AZ 분산 배치

**오토스케일링 정책 (prod ai-pool)**
- 트리거 조건: 노드 CPU 사용률 > 65% 또는 대기 중인 LangGraph Worker Pod 수 > 3 지속 3분
- 스케일 아웃: 현재 노드 수 + 1씩 단계적 확장 (최대 8노드)
- 스케일 인: CPU < 20% + 실행 중인 LangGraph Worker Pod 수 ≤ 1 지속 15분
- 쿨다운: 스케일 아웃 후 5분, 스케일 인 후 15분 대기
- 야간 절감: 22:00~06:00 KST 최소 노드 수 2개 유지 (업무 시간 외 부하 감소 대응)

**제약사항**
- min=2: prod HA 보장 최소값. 노드 1개 장애 시에도 LangGraph API 무중단 유지
- LangGraph Worker 급증 시 pgvector DB 연결 포화 방지를 위해 PgBouncer 적용 필수
- GPU 가속 미사용 (SCP SKE CPU 노드 기준). GPU 풀 필요 시 별도 SCP 콘솔 검토 필요

#### PROD batch-pool 상세

**권장 사용 사례**
- 대용량 데이터 처리 배치 Job (Kubernetes Job / CronJob)
- 야간 데이터 마이그레이션, 보고서 생성, 모델 재학습 파이프라인
- 처리 완료 후 노드 자동 반납 (scale-to-zero으로 비용 절감)

**오토스케일링 정책 (prod batch-pool, scale-to-zero)**
- 트리거 조건: `workload-type=batch` toleration을 가진 Pending Pod 발생 즉시 스케일 아웃
- 스케일 아웃: Pending Pod 수만큼 노드 추가 (최대 5노드)
- 스케일 인: 실행 중인 batch Pod 수 = 0 지속 5분 후 전체 노드 0으로 축소
- 쿨다운: 스케일 아웃 후 2분 (빠른 배치 시작 우선), 스케일 인 후 5분 대기

**제약사항**
- min=0 (scale-to-zero) — SCP SKE cluster-autoscaler가 반드시 활성화되어 있어야 함
- 배치 Job에 `activeDeadlineSeconds` 설정 권장 (무한 실행 방지)
- 노드 기동 시간 고려: SCP VM 기동 약 2~3분 소요 — 시간 민감 배치는 schedule 조정 필요
- `enable_deletion_protection = true` — 실행 중 Job이 있을 때 노드 풀 삭제 금지

---

## 워크로드-풀 매핑

| 워크로드 | DEV | STAGING | PROD |
|----------|-----|---------|------|
| ArgoCD | system-pool | system-pool | system-pool |
| OpenBao | system-pool | system-pool | system-pool |
| Umami | system-pool | system-pool | system-pool |
| CNPG Operator | system-pool | system-pool | system-pool |
| cert-manager | system-pool | system-pool | system-pool |
| External Secrets Operator | system-pool | system-pool | system-pool |
| CNPG PostgreSQL (클러스터) | app-pool | app-pool | app-pool |
| 앱 워크로드 (iTop 등) | app-pool | app-pool | app-pool |
| ClickHouse | signoz-pool | signoz-pool | signoz-pool |
| SigNoz | signoz-pool | signoz-pool | signoz-pool |
| OTel Collector | signoz-pool | signoz-pool | signoz-pool |
| LangGraph AI Agent | app-pool ⚠️ | ai-pool | ai-pool |
| 배치 처리 | - | - | batch-pool |

> ⚠️ DEV에는 ai-pool이 없으므로 LangGraph를 app-pool에 배치 — toleration 불필요, nodeSelector만 사용

---

## 리소스 추정

### DEV (기본 node_count 기준)

| pool명 | 노드 수 | vCore | RAM |
|--------|--------|-------|-----|
| system-pool | 1 | 8 | 16GB |
| app-pool | 1 | 8 | 16GB |
| signoz-pool | 1 | 8 | 16GB |
| **합계 (기본)** | **3** | **24** | **48GB** |
| **합계 (최대)** | 6 (app max=4) | 48 | 96GB |

### STAGING (기본 node_count 기준)

| pool명 | 노드 수 | vCore | RAM |
|--------|--------|-------|-----|
| system-pool | 2 | 16 | 32GB |
| app-pool | 2 | 16 | 32GB |
| signoz-pool | 1 | 8 | 16GB |
| ai-pool | 1 | 8 | 16GB |
| **합계 (기본)** | **6** | **48** | **96GB** |
| **합계 (최대)** | 13 (app max=6, ai max=4) | 104 | 208GB |

### PROD (기본 node_count 기준)

| pool명 | 노드 수 | vCore | RAM |
|--------|--------|-------|-----|
| system-pool | 3 | 24 | 48GB |
| app-pool | 3 | 24 | 48GB |
| signoz-pool | 2 | 16 | 32GB |
| ai-pool | 2 | 16 | 32GB |
| batch-pool | 0 | 0 | 0GB |
| **합계 (기본)** | **10** | **80** | **160GB** |
| **합계 (최대)** | 28 (app 10, ai 8, batch 5) | 296 | 528GB |

> batch-pool 최대: 5노드 × 16vC/32GB = 80vC/160GB 추가

---

## K8s 스케줄링 설정 예시

### system-pool 워크로드 (ArgoCD, OpenBao, Umami, CNPG Operator)

```yaml
# taint: node-role=system:NoSchedule
# label: workload-type=system
tolerations:
  - key: "node-role"
    operator: "Equal"
    value: "system"
    effect: "NoSchedule"
nodeSelector:
  workload-type: system
affinity:
  podAntiAffinity:
    preferredDuringSchedulingIgnoredDuringExecution:
      - weight: 100
        podAffinityTerm:
          labelSelector:
            matchLabels:
              app.kubernetes.io/name: argocd-server  # 각 앱 이름으로 교체
          topologyKey: kubernetes.io/hostname
```

### app-pool 워크로드 (CNPG PostgreSQL, 앱 워크로드)

```yaml
# taint 없음 — nodeSelector만 설정
nodeSelector:
  workload-type: app
affinity:
  podAntiAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
      - labelSelector:
          matchLabels:
            cnpg.io/cluster: my-postgres  # CNPG 클러스터 이름으로 교체
        topologyKey: kubernetes.io/hostname
```

### signoz-pool 워크로드 (ClickHouse, SigNoz)

```yaml
# taint: workload-type=monitoring:NoSchedule
# label: workload-type=monitoring
tolerations:
  - key: "workload-type"
    operator: "Equal"
    value: "monitoring"
    effect: "NoSchedule"
nodeSelector:
  workload-type: monitoring
```

### ai-pool 워크로드 (LangGraph AI Agent)

```yaml
# taint: workload-type=ai:NoSchedule
# label: workload-type=ai
tolerations:
  - key: "workload-type"
    operator: "Equal"
    value: "ai"
    effect: "NoSchedule"
nodeSelector:
  workload-type: ai
```

### batch-pool 워크로드 (배치 처리, prod only)

```yaml
# taint: workload-type=batch:NoSchedule
# label: workload-type=batch
# scale-to-zero: min_node_count=0 이므로 SCP SKE cluster-autoscaler 필수
tolerations:
  - key: "workload-type"
    operator: "Equal"
    value: "batch"
    effect: "NoSchedule"
nodeSelector:
  workload-type: batch
# 배치 Job 설정 예시
# activeDeadlineSeconds: 3600  # 최대 1시간 실행 제한
# backoffLimit: 3              # 실패 시 최대 3회 재시도
```

### DEV 환경에서 LangGraph (ai-pool 없을 때 app-pool 사용)

```yaml
# DEV: ai-pool 없음 → app-pool에 배치 (toleration 불필요, nodeSelector만)
nodeSelector:
  workload-type: app
# 또는 환경별 오버레이로 ai-pool taint 제거
```

---

## SCP 콘솔 확인 사항 및 현황

| 항목 | 상태 | 비고 |
|------|------|------|
| **s1v8m16** (8vCore, 16GB) 스펙 가용 여부 | ✅ 확인됨 | dev.tfvars apply 성공 (2026-03-08 기준) |
| **s1v16m32** (16vCore, 32GB) 스펙 가용 여부 | ⚠️ 확인 필요 | prod batch-pool 사용 예정 — SCP 콘솔 > 서버 타입에서 `s1v16m32` 검색 후 가용 여부 확인 |
| **K8s v1.32.8** SKE 지원 여부 | ✅ 확인됨 | dev apply 완료 |
| **방화벽 사이즈** small 이상 적용 여부 | ⚠️ 확인 필요 | 룰 5개 초과 시 medium 이상 필요. prod `create_firewall=true` — SCP 콘솔 > 방화벽 > 서비스 플랜에서 확인 |
| **AZ 표기 형식** 통일 | ⚠️ 조치 필요 | dev: `kr-west1a` (정상) / staging·prod tfvars: `KR-1a` (구형) → SCP Provider v3.1.7 허용 AZ명 확인 후 `kr-west1a`/`kr-west1b`로 통일 |
| **prod `squid_spec`** 형식 교체 | ⚠️ 조치 필요 | `s1.xlarge` → `s1v4m16` 형식으로 교체 필요. SCP 콘솔 > 서버 타입에서 xlarge 상당 스펙(`s1v4m16`) 확인 후 prod.tfvars 수정 |

---

## prod.tfvars 수정 필요 항목

### 1. squid_spec 형식 교체

```hcl
# 현재 (구형 형식 — 적용 불가)
squid_spec = "s1.xlarge"

# 수정 후 (SCP v2 형식 — SCP 콘솔 확인 후 적용)
squid_spec = "s1v4m16"  # 4vCore 16GB, xlarge 상당
```

### 2. user_access_cidr — WAF/CDN IP 대역 제한

프로덕션 운영 전 `0.0.0.0/0`을 SCP WAF/CDN 서비스의 실제 출구 IP 대역으로 교체해야 합니다.

SCP CDN·WAF 서비스는 고정된 공개 IP 대역을 제공합니다. SCP 콘솔 > WAF > IP 대역 또는 SCP 기술 지원을 통해 최신 대역을 확인하세요.

**구성 예시 (SCP CDN/WAF 대역 + 사무실 직접 접근)**:

```hcl
# prod.tfvars
user_access_cidr = [
  # SCP CDN/WAF 서비스 출구 IP 대역 (SCP 콘솔에서 확인 필요)
  # 아래는 예시 대역입니다 — 반드시 실제 SCP CDN IP로 교체하세요
  "211.188.0.0/16",   # SCP CDN 출구 IP 대역 예시 (실제값 확인 필요)
  "220.90.0.0/16",    # SCP WAF 출구 IP 대역 예시 (실제값 확인 필요)
  # 관리자 직접 접근 (WAF 우회 경로 — 운영 안정화 후 제거 검토)
  "203.244.197.0/24",
  "203.244.212.0/24",
  "122.101.136.0/24",
]
```

> **주의**: 위 CIDR은 예시입니다. SCP 기술 지원 포털(support.samsungsds.com) 또는 SCP 콘솔 > CDN > 서비스 정보에서 실제 CDN/WAF 출구 IP 대역을 확인하고 교체하세요.

### 3. staging user_access_cidr — 운영 전 제한 권장

```hcl
# staging.tfvars 현재
user_access_cidr = [
  "0.0.0.0/0", # 스테이징: 전체 허용
]

# 권장: 내부망 + 테스트 허용 범위로 제한
user_access_cidr = [
  "203.244.197.0/24",
  "203.244.212.0/24",
  "122.101.136.0/24",
  "211.52.180.128/32",
]
```

---

## 운영 참고사항

- **방화벽 룰 생성 시**: `tofu apply -parallelism=1` (SCP API 동시성 제한)
- **LB 생성**: SCP 콘솔 수동 생성 권장 (API v1.2 deprecated 2026-03-31)
- **batch-pool scale-to-zero**: `min_node_count=0` 이므로 SCP SKE cluster-autoscaler 설정 필수
- **prod 삭제 방지**: `enable_deletion_protection=true` — 노드 풀 삭제 시 콘솔 또는 별도 설정 해제 필요
- **AZ 형식 통일 우선순위**: staging/prod 최초 배포 전 반드시 AZ명 확인 및 `kr-west1a`/`kr-west1b` 형식으로 통일
- **squid_spec 교체 우선순위**: prod 배포 전 `s1.xlarge` → `s1v{cpu}m{mem}` 형식으로 반드시 교체
