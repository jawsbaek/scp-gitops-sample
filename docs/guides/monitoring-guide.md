# SCP 환경 모니터링 가이드

> SCP GitOps 인프라에서 Prometheus/Grafana 및 SignOZ를 활용한 모니터링 설정 가이드.
> 메트릭 수집, 대시보드 구성, 핵심 알림 규칙, SLA 추적 방법을 설명합니다.

---

## 목차

1. [모니터링 아키텍처 개요](#1-모니터링-아키텍처-개요)
2. [Prometheus 메트릭 수집 설정](#2-prometheus-메트릭-수집-설정)
3. [Grafana 대시보드 설정](#3-grafana-대시보드-설정)
4. [SignOZ 대시보드 설정](#4-signoz-대시보드-설정)
5. [핵심 알림 규칙 정의](#5-핵심-알림-규칙-정의)
6. [SLA 추적 방법](#6-sla-추적-방법)
7. [모니터링 운영 절차](#7-모니터링-운영-절차)

---

## 1. 모니터링 아키텍처 개요

```
SCP GitOps 모니터링 스택

┌─────────────────────────────────────────────────────────────┐
│  수집 레이어                                                  │
│  ┌─────────────┐  ┌──────────────┐  ┌────────────────────┐  │
│  │  Prometheus  │  │ OpenTelemetry│  │  Fluent Bit        │  │
│  │  (메트릭)    │  │ Collector    │  │  (로그)            │  │
│  │             │  │ (트레이스)   │  │                    │  │
│  └──────┬──────┘  └──────┬───────┘  └─────────┬──────────┘  │
│         │                │                    │              │
└─────────┼────────────────┼────────────────────┼─────────────┘
          │                │                    │
┌─────────▼────────────────▼────────────────────▼─────────────┐
│  저장·분석 레이어                                             │
│  ┌──────────────────────┐  ┌──────────────────────────────┐  │
│  │  Prometheus TSDB     │  │  SignOZ (ClickHouse 기반)    │  │
│  │  (단기 메트릭)        │  │  (트레이스 + 로그 + 메트릭)  │  │
│  └──────────────────────┘  └──────────────────────────────┘  │
└─────────────────────────────────────────────────────────────┘
          │                            │
┌─────────▼────────────────────────────▼─────────────────────┐
│  시각화·알림 레이어                                           │
│  ┌───────────────────┐  ┌──────────────────────────────┐    │
│  │  Grafana          │  │  SignOZ UI                   │    │
│  │  (메트릭 대시보드) │  │  (트레이스·로그 탐색)        │    │
│  └───────────────────┘  └──────────────────────────────┘    │
│  ┌───────────────────────────────────────────────────────┐   │
│  │  Alertmanager → GitLab/Slack/PagerDuty 알림           │   │
│  └───────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────┘
```

### 컴포넌트 배치

| 컴포넌트 | 네임스페이스 | 배포 방식 | 비고 |
|----------|-------------|-----------|------|
| Prometheus | `monitoring` | kube-prometheus-stack (Helm) | registry.example.com 미러 |
| Grafana | `monitoring` | kube-prometheus-stack 내장 | |
| Alertmanager | `monitoring` | kube-prometheus-stack 내장 | |
| SignOZ | `signoz` | signoz Helm 차트 | ClickHouse 포함 |
| OpenTelemetry Collector | `monitoring` | DaemonSet | |
| Fluent Bit | `monitoring` | DaemonSet | 노드당 1개 |

---

## 2. Prometheus 메트릭 수집 설정

### kube-prometheus-stack 설치

```yaml
# cluster-services/monitoring/kube-prometheus-stack/values.yaml

prometheus:
  prometheusSpec:
    # SCP 환경 메트릭 보존 기간
    retention: 15d
    retentionSize: "50GB"

    # SCP Object Storage를 장기 보존 백엔드로 활용 (Thanos Sidecar)
    thanos:
      image: registry.example.com/thanos/thanos:v0.36.1
      objectStorageConfig:
        secretName: thanos-objstore-config
        secretKey: objstore.yml

    storageSpec:
      volumeClaimTemplate:
        spec:
          storageClassName: scp-block-storage
          resources:
            requests:
              storage: 50Gi

    # SCP Pod 보안 정책 준수
    securityContext:
      runAsNonRoot: true
      runAsUser: 1000
      fsGroup: 2000
      readOnlyRootFilesystem: true

    # 추가 스크랩 설정 — SCP 인프라 컴포넌트
    additionalScrapeConfigs:
      - job_name: scp-node-metrics
        static_configs:
          - targets:
              - "service.example.internal:9100"
              - "service.example.internal:9100"
        relabel_configs:
          - source_labels: [__address__]
            target_label: instance

grafana:
  image:
    repository: registry.example.com/grafana/grafana
    tag: "11.4.0"

  # Grafana 관리자 비밀번호 (Kubernetes Secret 참조)
  admin:
    existingSecret: grafana-admin-secret
    userKey: admin-user
    passwordKey: admin-password

  # 데이터 소스 자동 프로비저닝
  datasources:
    datasources.yaml:
      apiVersion: 1
      datasources:
        - name: Prometheus
          type: prometheus
          url: http://prometheus-operated:9090
          isDefault: true
        - name: SignOZ
          type: signoz-datasource
          url: http://signoz-query-service.signoz:8080

alertmanager:
  alertmanagerSpec:
    image:
      repository: registry.example.com/prometheus/alertmanager
      tag: v0.27.0
```

### ServiceMonitor 설정 예시

애플리케이션 메트릭을 Prometheus가 수집하도록 ServiceMonitor를 등록합니다.

```yaml
# app-manifests/base/monitoring/servicemonitor.yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: app-metrics
  namespace: monitoring
  labels:
    # kube-prometheus-stack의 serviceMonitorSelector와 일치해야 함
    release: kube-prometheus-stack
spec:
  namespaceSelector:
    matchNames:
      - production
      - staging
  selector:
    matchLabels:
      app: my-app
  endpoints:
    - port: metrics
      path: /metrics
      interval: 30s
      scrapeTimeout: 10s
```

### SCP 인프라 메트릭 수집

SCP는 자체 메트릭 API를 제공하지 않으므로 node_exporter를 통해 VM 메트릭을 수집합니다.

```yaml
# cluster-services/monitoring/node-exporter/daemonset.yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: node-exporter
  namespace: monitoring
spec:
  selector:
    matchLabels:
      app: node-exporter
  template:
    metadata:
      labels:
        app: node-exporter
    spec:
      hostPID: true
      hostNetwork: true
      containers:
        - name: node-exporter
          image: registry.example.com/prometheus/node-exporter:v1.8.2
          args:
            - "--path.rootfs=/host"
            - "--collector.filesystem.ignored-mount-points=^/(dev|proc|sys|run)($|/)"
          ports:
            - containerPort: 9100
              hostPort: 9100
          securityContext:
            runAsNonRoot: true
            runAsUser: 65534
            readOnlyRootFilesystem: true
            allowPrivilegeEscalation: false
          volumeMounts:
            - name: host
              mountPath: /host
              readOnly: true
      volumes:
        - name: host
          hostPath:
            path: /
```

---

## 3. Grafana 대시보드 설정

### 대시보드 프로비저닝 (ConfigMap)

Grafana 대시보드를 GitOps로 관리합니다. ConfigMap에 JSON을 저장하면 Grafana가 자동으로 로드합니다.

```yaml
# cluster-services/monitoring/grafana/dashboards/configmap.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: grafana-dashboards
  namespace: monitoring
  labels:
    grafana_dashboard: "1"   # Grafana sidecar가 이 레이블을 감지
data:
  scp-cluster-overview.json: |
    {
      "title": "SCP 클러스터 개요",
      "uid": "scp-cluster-overview",
      ...
    }
```

### 핵심 대시보드 목록

| 대시보드 | UID | 설명 | 주요 패널 |
|----------|-----|------|-----------|
| SCP 클러스터 개요 | `scp-cluster-overview` | 전체 클러스터 상태 | CPU/메모리 사용률, 파드 상태, 노드 수 |
| SCP 네트워크 | `scp-network` | 네트워크 트래픽 | 인/아웃바운드 트래픽, 에러율, 레이턴시 |
| SCP 애플리케이션 SLI | `scp-app-sli` | 서비스 수준 지표 | 가용성, 에러율, p95/p99 레이턴시 |
| SCP 비용 추적 | `scp-cost` | 리소스 사용량 기반 비용 | 노드별 CPU/메모리 사용률, 비용 예측 |
| ArgoCD 동기화 상태 | `argocd-overview` | GitOps 동기화 현황 | Sync 상태, 마지막 동기화 시각 |
| OpenBao 상태 | `openbao-overview` | 시크릿 관리 서버 상태 | 요청률, 에러율, Seal 상태 |

### 주요 PromQL 쿼리

```promql
# 클러스터 CPU 사용률 (%)
100 - (avg by (instance) (irate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)

# 클러스터 메모리 사용률 (%)
(1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)) * 100

# 파드 재시작 횟수 (최근 1시간)
increase(kube_pod_container_status_restarts_total[1h]) > 0

# HTTP 에러율 (5xx 비율)
sum(rate(http_requests_total{status=~"5.."}[5m])) /
sum(rate(http_requests_total[5m])) * 100

# p99 응답 레이턴시 (초)
histogram_quantile(0.99, sum(rate(http_request_duration_seconds_bucket[5m])) by (le, service))

# ArgoCD 앱 동기화 상태 (0=Synced, 1=OutOfSync)
argocd_app_info{sync_status!="Synced"}

# 노드별 디스크 사용률
(node_filesystem_size_bytes{mountpoint="/"} - node_filesystem_avail_bytes{mountpoint="/"}) /
node_filesystem_size_bytes{mountpoint="/"} * 100
```

---

## 4. SignOZ 대시보드 설정

SignOZ는 분산 트레이싱, 로그 수집, 메트릭을 통합하는 SCP 환경 내 관측성 플랫폼입니다.

### SignOZ 설치

```yaml
# cluster-services/monitoring/signoz/values.yaml

global:
  storageClass: scp-block-storage
  image:
    registry: registry.example.com

clickhouse:
  image:
    repository: registry.example.com/clickhouse/clickhouse-server
    tag: "24.1.5-alpine"
  persistence:
    size: 100Gi

queryService:
  image:
    repository: registry.example.com/signoz/query-service
    tag: "0.45.0"
  securityContext:
    runAsNonRoot: true
    readOnlyRootFilesystem: true
    allowPrivilegeEscalation: false

frontend:
  image:
    repository: registry.example.com/signoz/frontend
    tag: "0.45.0"

otelCollector:
  image:
    repository: registry.example.com/signoz/signoz-otel-collector
    tag: "0.102.5"
```

### OpenTelemetry 계측 설정

애플리케이션에서 트레이스를 SignOZ로 전송하도록 설정합니다.

```yaml
# app-manifests/base/otel-config.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: otel-collector-config
  namespace: monitoring
data:
  config.yaml: |
    receivers:
      otlp:
        protocols:
          grpc:
            endpoint: 0.0.0.0:4317
          http:
            endpoint: 0.0.0.0:4318

    processors:
      batch:
        timeout: 1s
        send_batch_size: 1024
      resource:
        attributes:
          - key: deployment.environment
            value: "${ENVIRONMENT}"
            action: insert

    exporters:
      otlp:
        endpoint: "signoz-otel-collector.signoz:4317"
        tls:
          insecure: true

    service:
      pipelines:
        traces:
          receivers: [otlp]
          processors: [batch, resource]
          exporters: [otlp]
        metrics:
          receivers: [otlp]
          processors: [batch, resource]
          exporters: [otlp]
        logs:
          receivers: [otlp]
          processors: [batch, resource]
          exporters: [otlp]
```

### 애플리케이션 환경변수 설정

```yaml
# app-manifests/base/deployment.yaml (관련 부분)
env:
  - name: OTEL_EXPORTER_OTLP_ENDPOINT
    value: "http://otel-collector.monitoring:4317"
  - name: OTEL_SERVICE_NAME
    value: "my-app"
  - name: OTEL_RESOURCE_ATTRIBUTES
    value: "service.namespace=production,deployment.environment=prod"
  - name: OTEL_TRACES_SAMPLER
    value: "parentbased_traceidratio"
  - name: OTEL_TRACES_SAMPLER_ARG
    value: "0.1"   # prod: 10% 샘플링, dev: 1.0 (100%)
```

### SignOZ 핵심 대시보드

SignOZ UI(`https://service.example.internal`)에서 다음 대시보드를 활용합니다.

| 대시보드 | 경로 | 용도 |
|----------|------|------|
| 서비스 맵 | Services → Service Map | 마이크로서비스 간 의존성 및 에러 전파 시각화 |
| 트레이스 탐색기 | Traces | 느린 요청·에러 트레이스 원인 분석 |
| 로그 탐색기 | Logs | 구조화 로그 검색 및 필터링 |
| 알림 규칙 | Alerts | SignOZ 기반 알림 설정 |

---

## 5. 핵심 알림 규칙 정의

### Alertmanager 라우팅 설정

```yaml
# cluster-services/monitoring/alertmanager/config.yaml
apiVersion: v1
kind: Secret
metadata:
  name: alertmanager-kube-prometheus-stack
  namespace: monitoring
stringData:
  alertmanager.yaml: |
    global:
      slack_api_url: "${SLACK_WEBHOOK_URL}"
      resolve_timeout: 5m

    route:
      group_by: [alertname, cluster, namespace]
      group_wait: 30s
      group_interval: 5m
      repeat_interval: 4h
      receiver: slack-platform

      routes:
        # 긴급 알림 (P1) — 즉시 대응 필요
        - matchers:
            - severity = critical
          receiver: pagerduty-critical
          repeat_interval: 1h

        # 경고 알림 (P2) — Slack 채널
        - matchers:
            - severity = warning
          receiver: slack-platform
          repeat_interval: 4h

        # 정보성 알림 (P3) — 별도 채널
        - matchers:
            - severity = info
          receiver: slack-info

    receivers:
      - name: slack-platform
        slack_configs:
          - channel: "#scp-alerts-platform"
            title: "[{{ .Status | toUpper }}] {{ .CommonLabels.alertname }}"
            text: >-
              {{ range .Alerts }}
              *환경*: {{ .Labels.namespace }}
              *설명*: {{ .Annotations.description }}
              *런북*: {{ .Annotations.runbook_url }}
              {{ end }}

      - name: pagerduty-critical
        pagerduty_configs:
          - routing_key: "${PAGERDUTY_ROUTING_KEY}"
            description: "{{ .CommonLabels.alertname }}: {{ .CommonAnnotations.summary }}"
```

### 핵심 PrometheusRule 정의

```yaml
# cluster-services/monitoring/prometheus/rules/scp-alerts.yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: scp-core-alerts
  namespace: monitoring
  labels:
    release: kube-prometheus-stack
spec:
  groups:
    # ============================================================
    # 인프라 가용성 알림
    # ============================================================
    - name: scp.infrastructure
      interval: 30s
      rules:
        - alert: SCPNodeNotReady
          expr: kube_node_status_condition{condition="Ready", status="true"} == 0
          for: 5m
          labels:
            severity: critical
          annotations:
            summary: "SCP 노드 NotReady: {{ $labels.node }}"
            description: "노드 {{ $labels.node }}가 5분 이상 NotReady 상태입니다."
            runbook_url: "https://git.example.com/gitops/docs/runbooks/cluster-recovery.md"

        - alert: SCPNodeHighCPU
          expr: |
            100 - (avg by (instance) (irate(node_cpu_seconds_total{mode="idle"}[5m])) * 100) > 85
          for: 10m
          labels:
            severity: warning
          annotations:
            summary: "노드 CPU 사용률 과다: {{ $labels.instance }}"
            description: "{{ $labels.instance }}의 CPU 사용률이 10분간 85%를 초과했습니다. 현재: {{ $value | humanize }}%"

        - alert: SCPNodeHighMemory
          expr: |
            (1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)) * 100 > 90
          for: 5m
          labels:
            severity: warning
          annotations:
            summary: "노드 메모리 사용률 과다: {{ $labels.instance }}"
            description: "{{ $labels.instance }}의 메모리 사용률이 90%를 초과했습니다."

        - alert: SCPDiskSpaceLow
          expr: |
            (node_filesystem_size_bytes{mountpoint="/"} - node_filesystem_avail_bytes{mountpoint="/"}) /
            node_filesystem_size_bytes{mountpoint="/"} * 100 > 80
          for: 10m
          labels:
            severity: warning
          annotations:
            summary: "디스크 사용률 과다: {{ $labels.instance }}"
            description: "{{ $labels.instance }}의 루트 디스크 사용률이 80%를 초과했습니다."

    # ============================================================
    # Kubernetes 워크로드 알림
    # ============================================================
    - name: scp.kubernetes
      rules:
        - alert: PodCrashLooping
          expr: increase(kube_pod_container_status_restarts_total[15m]) > 3
          for: 0m
          labels:
            severity: critical
          annotations:
            summary: "파드 CrashLoop: {{ $labels.namespace }}/{{ $labels.pod }}"
            description: "파드 {{ $labels.pod }}가 15분간 3회 이상 재시작됐습니다."
            runbook_url: "https://git.example.com/gitops/docs/guides/troubleshooting-guide.md"

        - alert: PodNotReady
          expr: kube_pod_status_ready{condition="true"} == 0
          for: 10m
          labels:
            severity: warning
          annotations:
            summary: "파드 NotReady: {{ $labels.namespace }}/{{ $labels.pod }}"
            description: "파드 {{ $labels.pod }}가 10분 이상 Ready 상태가 아닙니다."

        - alert: DeploymentReplicasMismatch
          expr: |
            kube_deployment_spec_replicas != kube_deployment_status_available_replicas
          for: 15m
          labels:
            severity: warning
          annotations:
            summary: "Deployment 레플리카 불일치: {{ $labels.namespace }}/{{ $labels.deployment }}"
            description: "{{ $labels.deployment }}의 목표 레플리카와 실제 가용 레플리카가 15분간 다릅니다."

        - alert: PersistentVolumeClaimPending
          expr: kube_persistentvolumeclaim_status_phase{phase="Pending"} == 1
          for: 5m
          labels:
            severity: warning
          annotations:
            summary: "PVC Pending: {{ $labels.namespace }}/{{ $labels.persistentvolumeclaim }}"
            description: "PVC {{ $labels.persistentvolumeclaim }}이 5분간 Pending 상태입니다. SCP 스토리지 쿼터를 확인하세요."

    # ============================================================
    # ArgoCD 동기화 알림
    # ============================================================
    - name: scp.argocd
      rules:
        - alert: ArgoCDAppOutOfSync
          expr: argocd_app_info{sync_status!="Synced"} == 1
          for: 30m
          labels:
            severity: warning
          annotations:
            summary: "ArgoCD 앱 동기화 오류: {{ $labels.name }}"
            description: "ArgoCD 앱 {{ $labels.name }}이 30분간 OutOfSync 상태입니다."

        - alert: ArgoCDAppUnhealthy
          expr: argocd_app_info{health_status!="Healthy"} == 1
          for: 15m
          labels:
            severity: critical
          annotations:
            summary: "ArgoCD 앱 비정상: {{ $labels.name }}"
            description: "ArgoCD 앱 {{ $labels.name }}의 Health 상태가 {{ $labels.health_status }}입니다."

    # ============================================================
    # 애플리케이션 SLI 알림
    # ============================================================
    - name: scp.application
      rules:
        - alert: HighErrorRate
          expr: |
            sum(rate(http_requests_total{status=~"5.."}[5m])) by (service) /
            sum(rate(http_requests_total[5m])) by (service) * 100 > 1
          for: 5m
          labels:
            severity: critical
          annotations:
            summary: "서비스 에러율 과다: {{ $labels.service }}"
            description: "{{ $labels.service }}의 HTTP 5xx 에러율이 1%를 초과했습니다. 현재: {{ $value | humanize }}%"

        - alert: HighLatencyP99
          expr: |
            histogram_quantile(0.99,
              sum(rate(http_request_duration_seconds_bucket[5m])) by (le, service)
            ) > 2
          for: 5m
          labels:
            severity: warning
          annotations:
            summary: "p99 레이턴시 과다: {{ $labels.service }}"
            description: "{{ $labels.service }}의 p99 레이턴시가 2초를 초과했습니다. 현재: {{ $value | humanize }}초"

    # ============================================================
    # OpenBao (Vault) 알림
    # ============================================================
    - name: scp.openbao
      rules:
        - alert: OpenBaoSealed
          expr: vault_core_unsealed == 0
          for: 1m
          labels:
            severity: critical
          annotations:
            summary: "OpenBao Sealed 상태"
            description: "OpenBao 인스턴스가 Sealed 상태입니다. 시크릿 접근 불가."
            runbook_url: "https://git.example.com/gitops/docs/runbooks/vault-unseal.md"

        - alert: OpenBaoHighErrorRate
          expr: rate(vault_core_handle_request_count{status="fail"}[5m]) > 0.1
          for: 5m
          labels:
            severity: warning
          annotations:
            summary: "OpenBao 요청 에러율 과다"
            description: "OpenBao API 에러율이 분당 0.1 이상입니다."
```

---

## 6. SLA 추적 방법

### SLA 정의

| 서비스 | 가용성 목표 | 에러율 목표 | p99 레이턴시 목표 | 측정 주기 |
|--------|------------|------------|-----------------|-----------|
| API 서버 (prod) | 99.9% | < 0.1% | < 500ms | 월간 |
| API 서버 (staging) | 99.0% | < 1% | < 1s | 월간 |
| ArgoCD (prod) | 99.5% | - | - | 월간 |
| OpenBao (prod) | 99.9% | < 0.01% | - | 월간 |

### SLI/SLO 기반 PrometheusRule

```yaml
# cluster-services/monitoring/prometheus/rules/slo-alerts.yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: scp-slo-alerts
  namespace: monitoring
  labels:
    release: kube-prometheus-stack
spec:
  groups:
    - name: scp.slo
      rules:
        # ── SLI: 가용성 (성공 요청 비율) ──────────────────────────────
        - record: slo:sli_availability:ratio_rate5m
          expr: |
            sum(rate(http_requests_total{status!~"5..", service="api-server"}[5m]))
            /
            sum(rate(http_requests_total{service="api-server"}[5m]))

        # ── SLO 위반 경고 (error budget 소진율 기반) ─────────────────
        # 1시간 내 에러 소진율이 월간 에러 버짓의 2% 이상 소진 시 경고
        - alert: SLOErrorBudgetBurnRateFast
          expr: |
            (
              1 - sum(rate(http_requests_total{status!~"5..", service="api-server"}[1h]))
                / sum(rate(http_requests_total{service="api-server"}[1h]))
            ) > (14.4 * 0.001)
          for: 2m
          labels:
            severity: critical
            slo: api-server-availability
          annotations:
            summary: "SLO Error Budget 빠른 소진 — API 서버"
            description: >-
              API 서버의 가용성 SLO(99.9%) 에러 버짓이 빠르게 소진되고 있습니다.
              현재 에러율: {{ $value | humanizePercentage }}.
              이 속도가 지속되면 월간 에러 버짓 전체가 72분 내 소진됩니다.

        # 6시간 내 에러 소진율이 월간 에러 버짓의 5% 이상 소진 시 경고
        - alert: SLOErrorBudgetBurnRateSlow
          expr: |
            (
              1 - sum(rate(http_requests_total{status!~"5..", service="api-server"}[6h]))
                / sum(rate(http_requests_total{service="api-server"}[6h]))
            ) > (6 * 0.001)
          for: 15m
          labels:
            severity: warning
            slo: api-server-availability
          annotations:
            summary: "SLO Error Budget 점진적 소진 — API 서버"
            description: >-
              API 서버 에러 버짓이 지속적으로 소진되고 있습니다.
              현재 에러율: {{ $value | humanizePercentage }}.
```

### Grafana SLA 대시보드 쿼리

```promql
# 월간 가용성 (%)
(
  sum_over_time(slo:sli_availability:ratio_rate5m[30d]) /
  count_over_time(slo:sli_availability:ratio_rate5m[30d])
) * 100

# 남은 에러 버짓 (분 단위, 99.9% SLO 기준)
(
  sum_over_time(slo:sli_availability:ratio_rate5m[30d]) /
  count_over_time(slo:sli_availability:ratio_rate5m[30d])
  - 0.999
) / 0.001 * 43200   # 30일 × 24시간 × 60분

# 주간 에러 버짓 소진율 (%)
(
  1 - (
    sum(rate(http_requests_total{status!~"5..", service="api-server"}[7d]))
    / sum(rate(http_requests_total{service="api-server"}[7d]))
  )
) / 0.001 * 100
```

### 월간 SLA 리포트 생성

```bash
# 월간 SLA 데이터 추출 (Prometheus HTTP API 사용)
PROM_URL="http://prometheus.monitoring.svc.cluster.local:9090"
START=$(date -d "1 month ago" +%s)
END=$(date +%s)

# 가용성 계산
curl -s "${PROM_URL}/api/v1/query_range" \
  --data-urlencode "query=slo:sli_availability:ratio_rate5m" \
  --data-urlencode "start=${START}" \
  --data-urlencode "end=${END}" \
  --data-urlencode "step=3600" \
  | jq '[.data.result[0].values[] | .[1] | tonumber] | add / length * 100 | . * 100 | round / 100'

# p99 레이턴시 월간 평균
curl -s "${PROM_URL}/api/v1/query" \
  --data-urlencode "query=histogram_quantile(0.99, sum(rate(http_request_duration_seconds_bucket{service=\"api-server\"}[30d])) by (le))" \
  | jq '.data.result[0].value[1]'
```

---

## 7. 모니터링 운영 절차

### 신규 서비스 모니터링 온보딩 체크리스트

새 서비스를 클러스터에 배포할 때 다음 항목을 확인합니다.

- [ ] 애플리케이션 `/metrics` 엔드포인트 노출 (Prometheus 형식)
- [ ] `ServiceMonitor` 리소스 생성 (`app-manifests/<서비스>/monitoring/` 디렉토리)
- [ ] OpenTelemetry SDK 계측 적용 및 `OTEL_*` 환경변수 설정
- [ ] Grafana 서비스별 대시보드 생성 (ConfigMap으로 GitOps 관리)
- [ ] 에러율·레이턴시 알림 규칙 추가 (`PrometheusRule`)
- [ ] SLO 정의 및 에러 버짓 알림 설정

### 알림 대응 절차

```
알림 수신
    │
    ├─ severity: critical
    │   ├─ 즉시 대응 (15분 내)
    │   ├─ PagerDuty 인시던트 생성
    │   └─ 런북 참조 → 조치 → 포스트모텀 작성
    │
    └─ severity: warning
        ├─ Slack 확인 (1시간 내)
        ├─ 원인 파악 후 JIRA 티켓 생성
        └─ 다음 스프린트 내 조치
```

### Prometheus 저장소 용량 관리

```bash
# 현재 TSDB 용량 확인
kubectl exec -n monitoring prometheus-kube-prometheus-stack-prometheus-0 -- \
  df -h /prometheus

# 보존 기간 임시 조정 (긴급 시)
kubectl patch prometheuses.monitoring.coreos.com kube-prometheus-stack-prometheus \
  -n monitoring --type merge \
  -p '{"spec":{"retention":"7d"}}'

# TSDB 컴팩션 강제 실행 (용량 회수)
kubectl exec -n monitoring prometheus-kube-prometheus-stack-prometheus-0 -- \
  curl -X POST http://localhost:9090/-/reload
```

### 모니터링 스택 헬스체크

```bash
# Prometheus 상태 확인
kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus

# Alertmanager 상태 확인
kubectl get pods -n monitoring -l app.kubernetes.io/name=alertmanager

# SignOZ 전체 상태 확인
kubectl get pods -n signoz

# 알림 발송 테스트 (Alertmanager)
kubectl exec -n monitoring alertmanager-kube-prometheus-stack-alertmanager-0 -- \
  amtool alert add alertname=TestAlert severity=warning \
    --alertmanager.url=http://localhost:9093

# Prometheus 타겟 스크랩 상태 확인
kubectl port-forward -n monitoring svc/kube-prometheus-stack-prometheus 9090:9090 &
curl -s http://localhost:9090/api/v1/targets | jq '.data.activeTargets[] | select(.health != "up") | {job, instance, lastError}'
```

---

## 관련 문서

| 문서 | 내용 |
|------|------|
| [troubleshooting-guide.md](./troubleshooting-guide.md) | 알림 수신 후 장애 진단·해결 |
| [disaster-recovery-checklist.md](./disaster-recovery-checklist.md) | 모니터링 시스템 자체 장애 복구 |
| [cluster-services/monitoring/](../../cluster-services/monitoring/) | 모니터링 스택 매니페스트 |
| [cluster-services/monitoring/signoz/](../../cluster-services/monitoring/signoz/) | SignOZ 설치 파일 |
| [ARCHITECTURE.md](../ARCHITECTURE.md) | 전체 인프라 아키텍처 |

---

> 마지막 업데이트: 2026-03-09
