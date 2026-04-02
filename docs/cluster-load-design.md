# 클러스터 워크로드 로드 설계 문서

## 개요

신규 서비스(iTop · Umami · CNPG · OpenBao · SigNoz · LangGraph Agent) 구축에 따른
클러스터 리소스 요구사항 분석 및 노드풀 설계 반영 내용.

**최종 업데이트**: 2026-03-09
**대상 환경**: dev (우선) → staging → prod

> **관련 문서**: 환경별 노드풀 스펙·taint·오토스케일 설계 → [`docs/node-pool-design.md`](./node-pool-design.md)

---

## 전체 서비스 리소스 요구사항

### Dev 환경 전체 워크로드 맵

```
┌──────────────────────────────────────────────────────────────┐
│  system-pool (1× s1v8m16: 8vCPU / 16GB)                     │
│  Taint: node-role=system:NoSchedule                          │
│                                                               │
│  ArgoCD (server+ctrl+repo+appset+redis) ─── 600m / 770Mi    │
│  OpenBao standalone dev ────────────────── 100m / 128Mi      │
│  OpenBao injector ──────────────────────── 50m / 50Mi        │
│  CNPG Operator ─────────────────────────── 100m / 256Mi      │
│  cert-manager ──────────────────────────── 100m / 128Mi      │
│  External Secrets Operator ─────────────── 50m / 64Mi        │
│  Registry Mirror DaemonSet ─────────────── 50m / 64Mi        │
│  ─────────────────────────────────────────────────────────── │
│  합계 requests: ~1,050m CPU / ~1.5Gi RAM                     │
│  여유 (K8s 오버헤드 ~500m/500Mi 차감): 6.5vCPU / 14Gi       │
└──────────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────────┐
│  app-pool (1~3× s1v8m16: 8vCPU / 16GB per node)             │
│  Taint: 없음 (기본 풀)  Auto-scale: 1→4                     │
│                                                               │
│  iTop (PHP app) ────────────────────────── 250m / 512Mi      │
│  Umami (Next.js) ───────────────────────── 100m / 256Mi      │
│  itop-db (CNPG primary, PG16) ──────────── 500m / 512Mi      │
│  umami-db (CNPG primary, PG16) ─────────── 500m / 512Mi      │
│  langraph-agent-db (CNPG, PG16+pgvector) ─ 500m / 1Gi       │
│  LangGraph API (FastAPI, dev 1 replica) ─── 250m / 512Mi     │
│  LangGraph Worker (dev 1 replica) ──────── 500m / 1Gi        │
│  LangGraph CronJob Scheduler (periodic) ─── 100m / 256Mi     │
│  ─────────────────────────────────────────────────────────── │
│  합계 requests: ~2,700m CPU / ~4.9Gi RAM                     │
│  1노드 여유 (오버헤드 차감): 7vCPU / 15.5Gi → 1노드 수용    │
│  Auto-scale 최대: 4노드 (확장 시 headroom 충분)              │
└──────────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────────┐
│  signoz-pool (1× s1v8m16: 8vCPU / 16GB)                     │
│  Taint: workload-type=monitoring:NoSchedule                  │
│                                                               │
│  ClickHouse (dev 1 node, 50Gi PVC) ─────── 500m / 2Gi       │
│  SigNoz (UI + API, 1 replica) ──────────── 500m / 1Gi        │
│  OTel Collector (1 replica) ────────────── 100m / 256Mi      │
│  ─────────────────────────────────────────────────────────── │
│  합계 requests: ~1,100m CPU / ~3.3Gi RAM                     │
│  여유 (오버헤드 차감): 6.5vCPU / 12.2Gi                     │
└──────────────────────────────────────────────────────────────┘
```

---

## 서비스별 상세 리소스 요구사항

### 플랫폼 서비스 (system-pool)

| 서비스 | 노드풀 | CPU Req | Mem Req | CPU Limit | Mem Limit | 비고 |
|--------|--------|---------|---------|-----------|-----------|------|
| ArgoCD Server | system | 100m | 128Mi | 500m | 512Mi | `--insecure` 모드 |
| ArgoCD Controller | system | 250m | 256Mi | 1000m | 1Gi | ApplicationSet 포함 |
| ArgoCD Repo Server | system | 100m | 128Mi | 500m | 512Mi | |
| ArgoCD AppSet | system | 50m | 64Mi | 200m | 256Mi | |
| ArgoCD Redis | system | 50m | 64Mi | 200m | 256Mi | |
| OpenBao (dev standalone) | system | 100m | 128Mi | 500m | 512Mi | HA 비활성, Shamir unseal |
| OpenBao Injector | system | 50m | 50Mi | 250m | 256Mi | |
| CNPG Operator | system | 100m | 256Mi | 500m | 512Mi | cloudnative-pg v1.24 |
| cert-manager | system | 100m | 128Mi | 300m | 256Mi | |
| External Secrets Operator | system | 50m | 64Mi | 300m | 512Mi | |
| Registry Mirror DaemonSet | system | 50m | 64Mi | 200m | 128Mi | |
| **system-pool 합계** | | **1,000m** | **1.35Gi** | **4.45** | **4.7Gi** | |

### 앱 서비스 (app-pool)

| 서비스 | 노드풀 | CPU Req | Mem Req | CPU Limit | Mem Limit | 비고 |
|--------|--------|---------|---------|-----------|-----------|------|
| iTop (PHP) | app | 250m | 512Mi | 1000m | 2Gi | readOnlyRootFilesystem, emptyDir |
| Umami (Next.js) | app | 100m | 256Mi | 500m | 512Mi | |
| itop-db (CNPG primary) | app | 500m | 512Mi | 2000m | 2Gi | PG16, 20Gi PVC |
| umami-db (CNPG primary) | app | 500m | 512Mi | 2000m | 2Gi | PG16, 20Gi PVC |
| langraph-agent-db (CNPG) | app | 500m | 1Gi | 2000m | 4Gi | PG16+pgvector, 20Gi PVC |
| LangGraph API (dev ×1) | app | 250m | 512Mi | 1000m | 2Gi | FastAPI, port 8000 |
| LangGraph Worker (dev ×1) | app | 500m | 1Gi | 2000m | 4Gi | LangGraph StateGraph |
| LangGraph Scheduler (CronJob) | app | 100m | 256Mi | 500m | 512Mi | */15 * * * * |
| **app-pool 합계 (dev)** | | **2,700m** | **4.9Gi** | **11** | **17Gi** | |

### 관측성 서비스 (signoz-pool)

| 서비스 | 노드풀 | CPU Req | Mem Req | CPU Limit | Mem Limit | 비고 |
|--------|--------|---------|---------|-----------|-----------|------|
| ClickHouse (dev ×1) | signoz | 500m | 2Gi | 1000m | 4Gi | 50Gi PVC (dev 축소) |
| SigNoz (dev ×1) | signoz | 500m | 1Gi | 2000m | 4Gi | |
| OTel Collector (dev ×1) | signoz | 100m | 256Mi | 500m | 512Mi | OTLP gRPC:4317, HTTP:4318 |
| **signoz-pool 합계** | | **1,100m** | **3.3Gi** | **3.5** | **8.5Gi** | |

---

## QoS 클래스별 Pod 분류

Kubernetes는 리소스 request/limit 설정에 따라 Pod에 QoS 클래스를 자동 부여합니다.
QoS 클래스는 노드 메모리 부족(OOM) 시 퇴거(eviction) 우선순위를 결정합니다.

### QoS 클래스 기준

| QoS 클래스 | 조건 | 특징 | 퇴거 우선순위 |
|------------|------|------|---------------|
| **Guaranteed** | 모든 컨테이너의 CPU/Memory request == limit | 가장 안정적, 예측 가능 | 가장 낮음 (마지막 퇴거) |
| **Burstable** | 최소 1개 컨테이너에 request 설정, Guaranteed 미충족 | 버스트 허용, 중간 안정성 | 중간 |
| **BestEffort** | request/limit 미설정 | 유휴 리소스 활용, 불안정 | 가장 높음 (가장 먼저 퇴거) |

### 서비스별 QoS 분류

#### Guaranteed (request == limit)

운영 안정성이 최우선인 데이터 레이어와 보안 컴포넌트에 적용합니다.

| Pod | CPU req/limit | Mem req/limit | 이유 |
|-----|--------------|---------------|------|
| itop-db (CNPG primary) | 500m / 500m | 512Mi / 512Mi | DB 성능 보장 필수 |
| umami-db (CNPG primary) | 500m / 500m | 512Mi / 512Mi | DB 성능 보장 필수 |
| langraph-agent-db (CNPG) | 500m / 500m | 1Gi / 1Gi | pgvector 연산 안정성 |
| OpenBao (standalone) | 100m / 100m | 128Mi / 128Mi | 비밀 관리 서비스 안정성 |
| ClickHouse (dev) | 500m / 500m | 2Gi / 2Gi | 관측성 데이터 손실 방지 |

> **운영 참고**: CNPG Operator가 관리하는 PostgreSQL 클러스터는 `PodDisruptionBudget`을 자동 생성합니다.
> Primary Pod은 항상 Guaranteed 클래스를 권장합니다.

#### Burstable (request < limit)

평상시 낮은 리소스를 사용하지만 트래픽 급증 시 버스트가 필요한 앱에 적용합니다.

| Pod | CPU req → limit | Mem req → limit | 이유 |
|-----|----------------|-----------------|------|
| ArgoCD Server | 100m → 500m | 128Mi → 512Mi | 동기화 이벤트 시 CPU 급증 |
| ArgoCD Controller | 250m → 1000m | 256Mi → 1Gi | 대규모 Sync 작업 버스트 |
| iTop (PHP) | 250m → 1000m | 512Mi → 2Gi | 요청량 변동 큰 웹 앱 |
| Umami (Next.js) | 100m → 500m | 256Mi → 512Mi | SSR 렌더링 버스트 |
| LangGraph API | 250m → 1000m | 512Mi → 2Gi | LLM 추론 요청 큐 처리 |
| LangGraph Worker | 500m → 2000m | 1Gi → 4Gi | 그래프 실행 CPU 집약 |
| SigNoz (UI+API) | 500m → 2000m | 1Gi → 4Gi | 대시보드 쿼리 버스트 |
| OTel Collector | 100m → 500m | 256Mi → 512Mi | 트레이스 수집량 변동 |
| cert-manager | 100m → 300m | 128Mi → 256Mi | 인증서 갱신 시 버스트 |
| CNPG Operator | 100m → 500m | 256Mi → 512Mi | 클러스터 조정 작업 |

#### BestEffort (미권장)

본 프로젝트에서는 BestEffort Pod을 **사용하지 않습니다**.
모든 워크로드에 최소한의 request를 설정하여 스케줄러가 적절한 노드를 선택하도록 합니다.

---

## HPA / VPA 정책

### HPA (Horizontal Pod Autoscaler)

수평 확장은 CPU/메모리 사용률 또는 커스텀 메트릭 기반으로 Pod 수를 조정합니다.

#### 적용 대상 및 설정

| 서비스 | 환경 | 최소 replica | 최대 replica | 트리거 지표 | 목표값 |
|--------|------|-------------|-------------|------------|--------|
| LangGraph API | dev | 1 | 3 | CPU 사용률 | 60% |
| LangGraph API | staging/prod | 2 | 8 | CPU 사용률 + 큐 깊이 | 60% / 큐 100 |
| LangGraph Worker | dev | 1 | 4 | CPU 사용률 | 70% |
| LangGraph Worker | staging/prod | 2 | 12 | CPU 사용률 | 70% |
| iTop (PHP) | staging/prod | 2 | 6 | CPU 사용률 | 65% |
| Umami (Next.js) | staging/prod | 2 | 6 | CPU 사용률 | 65% |
| OTel Collector | staging/prod | 2 | 4 | 수신 트레이스 수/초 | 5,000/초 |

```yaml
# LangGraph API HPA 예시 (dev)
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: langgraph-api-hpa
  namespace: langgraph
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: langgraph-api
  minReplicas: 1
  maxReplicas: 3
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 60
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 60    # 급격한 스케일업 방지
      policies:
        - type: Pods
          value: 2
          periodSeconds: 60
    scaleDown:
      stabilizationWindowSeconds: 300   # 안정화 후 스케일다운
      policies:
        - type: Pods
          value: 1
          periodSeconds: 120
```

#### HPA 제외 대상 (이유)

| 서비스 | 제외 이유 |
|--------|-----------|
| CNPG PostgreSQL Pods | CNPG Operator가 직접 관리. HPA와 충돌 가능 |
| ArgoCD Controller | 싱글톤 패턴 필수. 다중 Controller 충돌 위험 |
| OpenBao | Raft 쿼럼 기반 HA. replica 수 변경 시 쿼럼 재구성 필요 |
| ClickHouse | 샤딩/레플리케이션은 ClickHouse 자체 관리 |

### VPA (Vertical Pod Autoscaler)

수직 확장은 Pod의 CPU/메모리 request 값을 자동 조정합니다.
본 프로젝트에서는 **추천(Recommendation) 모드**만 활성화하고, 자동 적용(Auto)은 운영 안정화 후 검토합니다.

#### VPA 적용 전략

| 모드 | 설명 | 적용 대상 |
|------|------|-----------|
| `Off` | VPA 비활성 | HPA가 적용된 Pod (HPA+VPA 동시 사용 금지) |
| `Initial` | Pod 생성 시 1회만 적용 | DB, OpenBao 등 재시작 비용 큰 서비스 |
| `Recreate` | 권장값 초과 시 Pod 재시작 | 배치 워크로드, CronJob |
| `Auto` | 자동 적용 (미사용) | — (2단계 이후 검토) |

```yaml
# CNPG DB VPA 예시 (Initial 모드)
apiVersion: autoscaling.k8s.io/v1
kind: VerticalPodAutoscaler
metadata:
  name: itop-db-vpa
  namespace: itop
spec:
  targetRef:
    apiVersion: postgresql.cnpg.io/v1
    kind: Cluster
    name: itop-db
  updatePolicy:
    updateMode: "Initial"   # 최초 생성 시에만 request 조정
  resourcePolicy:
    containerPolicies:
      - containerName: postgres
        minAllowed:
          cpu: 200m
          memory: 256Mi
        maxAllowed:
          cpu: 4000m
          memory: 8Gi
```

---

## 노드 친화성 / 비친화성 규칙

### nodeSelector + Taint/Toleration 기본 설계

```yaml
# system-pool 워크로드 (CNPG Operator, ArgoCD, OpenBao 등)
nodeSelector:
  workload-type: system
tolerations:
  - key: node-role
    value: system
    effect: NoSchedule

# app-pool 워크로드 (iTop, Umami, CNPG clusters, LangGraph dev)
# taint 없음 → nodeSelector만
nodeSelector:
  workload-type: app

# signoz-pool 워크로드 (ClickHouse, SigNoz, OTel Collector)
nodeSelector:
  workload-type: monitoring
tolerations:
  - key: workload-type
    value: monitoring
    effect: NoSchedule

# ai-pool 워크로드 (LangGraph Agent - staging/prod 전용)
nodeSelector:
  workload-type: ai
tolerations:
  - key: workload-type
    value: ai
    effect: NoSchedule
```

### Pod 친화성 (podAffinity) — 동일 노드 배치 선호

지연(latency)에 민감한 서비스 쌍은 동일 노드에 배치를 선호합니다.

```yaml
# iTop App ↔ itop-db: 동일 노드 배치 선호 (네트워크 지연 최소화)
affinity:
  podAffinity:
    preferredDuringSchedulingIgnoredDuringExecution:
      - weight: 80
        podAffinityTerm:
          labelSelector:
            matchLabels:
              app: itop-db
          topologyKey: kubernetes.io/hostname

# LangGraph API ↔ LangGraph Worker: 동일 노드 선호 (공유 스토리지 접근)
affinity:
  podAffinity:
    preferredDuringSchedulingIgnoredDuringExecution:
      - weight: 60
        podAffinityTerm:
          labelSelector:
            matchLabels:
              app: langgraph-worker
          topologyKey: kubernetes.io/hostname
```

### Pod 비친화성 (podAntiAffinity) — 분산 배치 강제

고가용성을 위해 동일 서비스의 replica는 서로 다른 노드에 배치합니다.

```yaml
# staging/prod: 동일 서비스 replica 분산 배치 강제
affinity:
  podAntiAffinity:
    # 강제(Hard): 동일 노드에 동일 앱의 replica 2개 이상 금지
    requiredDuringSchedulingIgnoredDuringExecution:
      - labelSelector:
          matchLabels:
            app: langgraph-api   # 대상 서비스로 변경
        topologyKey: kubernetes.io/hostname

    # 권장(Soft): 다른 가용 영역에 분산 선호 (SCP 멀티 AZ 지원 시)
    preferredDuringSchedulingIgnoredDuringExecution:
      - weight: 100
        podAffinityTerm:
          labelSelector:
            matchLabels:
              app: langgraph-api
          topologyKey: topology.kubernetes.io/zone
```

### CNPG PostgreSQL 클러스터 배치 전략

CNPG는 자체 `topologySpreadConstraints`를 지원합니다.
Primary와 Replica를 서로 다른 노드에 배치하여 단일 노드 장애 시 자동 failover를 보장합니다.

```yaml
# CNPG Cluster 예시 (staging: primary + replica 분리)
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata:
  name: itop-db
spec:
  instances: 2  # staging: primary 1 + replica 1
  topologySpreadConstraints:
    - maxSkew: 1
      topologyKey: kubernetes.io/hostname
      whenUnsatisfiable: DoNotSchedule
      labelSelector:
        matchLabels:
          cnpg.io/cluster: itop-db
```

---

## 피크 시간대 트래픽 패턴

실제 운영 환경의 SCP GitOps 플랫폼 특성상 다음과 같은 트래픽 패턴이 예상됩니다.

### 예상 피크 패턴 (한국 시간 KST 기준)

```
트래픽 강도
  높음 │       ████                    ████
       │      ██  ██                  ██  ██
  중간 │  ████      ████████      ████      ████
       │ ██              ████████              ██
  낮음 │                                          ██
       └────────────────────────────────────────────
       0  2  4  6  8  10  12  14  16  18  20  22  24 (KST)
                  ↑          ↑
              출근 피크    오후 피크
             (09-11시)    (14-17시)
```

### 서비스별 트래픽 특성

| 서비스 | 피크 시간대 (KST) | 트래픽 패턴 | HPA 대응 |
|--------|-----------------|------------|---------|
| **iTop** (IT 서비스 관리) | 평일 09~11시, 14~17시 | 업무 시간 집중형 | CPU 65% 기준 스케일업 |
| **Umami** (웹 분석) | 평일 09~18시 | 업무 시간 지속형 | CPU 65% 기준 스케일업 |
| **LangGraph API** | 평일 10~12시, 14~18시 | LLM 요청 배치형 | CPU+큐 복합 지표 |
| **LangGraph Worker** | 비동기 — 큐 기반 | 배치 작업 집약형 | 큐 깊이 기반 스케일업 |
| **SigNoz / OTel** | 피크와 동일 (수집량 연동) | 앱 트래픽 종속형 | 수집 스루풋 기준 |
| **ArgoCD** | 평일 09~10시 (배포 시간) | 배포 이벤트 스파이크형 | HPA 미적용 (싱글톤) |

### 드리프트 감지 스케줄과 부하

```yaml
# .github/workflows/drift-detect.yaml 스케줄
# 평일 KST 09:00 (UTC 00:00) — 업무 시작 전 인프라 상태 확인
# tofu plan 실행 중 SCP API 호출 집중 → -parallelism=3 제한 적용
schedule:
  - cron: "0 0 * * 1-5"
```

> **운영 주의사항**: 드리프트 감지 CronJob 실행 시 SCP API Rate Limit(429) 회피를 위해
> `-parallelism=3` 옵션이 필수입니다. 피크 시간(09~10시) 배포와 드리프트 감지가 겹치면
> API 호출 집중으로 인한 지연이 발생할 수 있습니다.

### 야간 배치 작업 (오프피크 활용)

| 작업 | 스케줄 (KST) | 소요 리소스 | 비고 |
|------|-------------|-----------|------|
| LangGraph Scheduler CronJob | */15 * * * * | 100m / 256Mi | 15분마다 경량 작업 |
| 데이터베이스 백업 (CNPG) | 01:00 (평일) | DB primary 부하 증가 | SCP Object Storage 백업 |
| 드리프트 감지 | 09:00 (평일) | GitHub Actions runner | -parallelism=3 |
| 이미지 취약점 스캔 | 02:00 (매일) | CI runner | Trivy/Grype 스캔 |

---

## 노드풀 스펙 변경 사항

### Dev 환경 변경 내역 (dev.tfvars)

| 노드풀 | 변경 전 | 변경 후 | 이유 |
|--------|---------|---------|------|
| system-pool | s1v4m8 (4vC/8GB) | **s1v8m16 (8vC/16GB)** | CNPG Operator + ArgoCD + OpenBao + cert-manager 동시 실행 여유 확보 |
| app-pool | s1v4m8 × 1~3 | **s1v8m16 × 1~4** | CNPG 클러스터 3개 + 앱 3개 + LangGraph 동시 수용 |
| signoz-pool | s1v4m8 (4vC/8GB) | **s1v8m16 (8vC/16GB)** | ClickHouse 메모리 여유 확보 (기존 주석에서 권장) |

**Dev 총 리소스 변경:**

| 항목 | 변경 전 | 변경 후 |
|------|---------|---------|
| 기본 노드 수 | 3 | 3 |
| 기본 vCPU | 12 | **24** |
| 기본 RAM | 24GB | **48GB** |
| 최대 노드 수 | 5 | **6** |
| 최대 vCPU | 20 | **48** |
| 최대 RAM | 40GB | **96GB** |

---

## 노드풀 ↔ 워크로드 스케줄링 매핑

### 환경별 LangGraph Agent 배포 전략

| 환경 | 노드풀 | 이유 |
|------|--------|------|
| dev | app-pool | ai-pool 미존재 (비용 절감), app-pool 여유 충분 |
| staging | ai-pool (s1v8m16 ×1~4) | 전용 풀에서 LLM 추론 격리 |
| prod | ai-pool (s1v8m16 ×2~8) | HA 보장, 오토스케일 |

---

## PVC 스토리지 요구사항

| 서비스 | StorageClass | 용량 | 접근모드 | 비고 |
|--------|-------------|------|---------|------|
| OpenBao (dev) | scp-block-storage-retain | 10Gi | RWO | Raft 데이터 |
| itop-db (CNPG) | scp-block-storage-retain | 20Gi | RWO | PostgreSQL 데이터 |
| umami-db (CNPG) | scp-block-storage-retain | 20Gi | RWO | PostgreSQL 데이터 |
| langraph-agent-db (CNPG) | scp-block-storage-retain | 20Gi | RWO | PostgreSQL+pgvector |
| SigNoz (alert rules) | scp-block-storage-retain | 5Gi | RWO | |
| ClickHouse (dev) | scp-block-storage-retain | 50Gi | RWO | 관측성 데이터 |
| **Dev 총 PVC** | | **125Gi** | | |

---

## Staging / Prod 확장 설계

### Staging 추가 변경 (staging.tfvars)
- system-pool: s1v8m16 × 2 (HA)
- app-pool: s1v8m16 × 2~6 (CNPG ×3 + 앱 ×3 HA 레플리카)
- signoz-pool: s1v8m16 × 1 (ClickHouse 2노드 권장 → s1v16m32 고려)
- ai-pool: s1v8m16 × 1~4 (LangGraph Agent 전용)

### Prod 추가 변경 (prod.tfvars)
- system-pool: s1v8m16 × 3 (멀티 AZ HA)
- app-pool: s1v8m16 × 3~10 (CNPG HA 3 replica + 앱 HA)
- signoz-pool: s1v8m16 × 2 (ClickHouse HA 2노드)
- ai-pool: s1v8m16 × 2~8 (LangGraph 오토스케일)
- batch-pool: s1v16m32 × 0~5 (scale-to-zero)

---

## 검증 명령어

```bash
# 노드별 리소스 할당 현황
kubectl describe nodes | grep -A 5 "Allocated resources"

# 네임스페이스별 리소스 사용량
kubectl top pods -A --sort-by=memory

# CNPG 클러스터 상태
kubectl get cluster -A -o wide

# 노드풀 라벨 확인
kubectl get nodes --show-labels | grep workload-type

# PVC 상태
kubectl get pvc -A

# HPA 상태 확인
kubectl get hpa -A

# VPA 추천값 확인
kubectl get vpa -A -o custom-columns=\
'NAME:.metadata.name,MODE:.spec.updatePolicy.updateMode,\
CPU-REQ:.status.recommendation.containerRecommendations[0].target.cpu,\
MEM-REQ:.status.recommendation.containerRecommendations[0].target.memory'

# Pod QoS 클래스 확인
kubectl get pods -A -o custom-columns=\
'NAMESPACE:.metadata.namespace,NAME:.metadata.name,QOS:.status.qosClass'

# 노드 친화성 규칙 확인
kubectl get pods -A -o json | \
  jq '.items[] | select(.spec.affinity != null) | {name: .metadata.name, affinity: .spec.affinity}'
```
