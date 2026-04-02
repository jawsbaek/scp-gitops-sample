# SCP SKE 환경 eBPF 기반 모니터링 분석

> 작성일: 2026-03-10

---

## 목차

1. [eBPF 기반 모니터링 개요](#1-ebpf-기반-모니터링-개요)
2. [SCP SKE 환경 적용 가능성 분석](#2-scp-ske-환경-적용-가능성-분석)
3. [주요 도구 비교](#3-주요-도구-비교)
4. [SCP 제약사항 내 적용 방안](#4-scp-제약사항-내-적용-방안)
5. [도입 권고사항](#5-도입-권고사항)

---

## 1. eBPF 기반 모니터링 개요

### 1.1 eBPF란?

eBPF(extended Berkeley Packet Filter)는 Linux 커널에서 샌드박스 프로그램을 안전하게 실행하는 기술입니다.
에이전트 없이(agentless) 커널 수준에서 네트워크, 보안, 성능 데이터를 수집할 수 있습니다.

```
┌─────────────────────────────────────┐
│          사용자 공간 (User Space)     │
│  ┌─────────┐  ┌──────┐  ┌────────┐ │
│  │ Hubble  │  │Pixie │  │Tetragon│ │
│  └────┬────┘  └──┬───┘  └───┬────┘ │
├───────┼──────────┼──────────┼───────┤
│       ▼          ▼          ▼       │
│         커널 공간 (Kernel Space)      │
│  ┌─────────────────────────────┐    │
│  │        eBPF 프로그램          │    │
│  │  (kprobes, tracepoints,     │    │
│  │   XDP, TC hooks)            │    │
│  └─────────────────────────────┘    │
└─────────────────────────────────────┘
```

### 1.2 모니터링 활용 영역

| 영역 | 수집 데이터 | 기존 방식 대비 장점 |
|------|-----------|-------------------|
| 네트워크 가시성 | Pod 간 트래픽, L7 프로토콜 | sidecar 없이 수집 |
| 보안 감사 | syscall, 파일 접근, 프로세스 | 커널 레벨 무결성 |
| 성능 프로파일링 | CPU, 메모리, I/O 레이턴시 | 오버헤드 < 1% |
| 서비스 맵 | 서비스 간 의존성 자동 감지 | 코드 수정 불필요 |

---

## 2. SCP SKE 환경 적용 가능성 분석

### 2.1 SKE 커널 버전 확인

eBPF 도구들의 최소 커널 요구사항:

| 도구 | 최소 커널 | SKE Ubuntu 22.04 커널 | 호환 여부 |
|------|----------|----------------------|---------|
| Cilium | 4.19+ | 5.15.x | ✅ 호환 |
| Hubble | 4.19+ | 5.15.x | ✅ 호환 |
| Pixie | 4.14+ | 5.15.x | ✅ 호환 |
| Tetragon | 5.3+ | 5.15.x | ✅ 호환 |
| Falco (eBPF) | 5.8+ | 5.15.x | ✅ 호환 |

> SKE v1.32.x 기준 워커 노드 OS: Ubuntu 22.04 (커널 5.15.x)

### 2.2 SCP SKE CNI 호환성

```mermaid
graph TD
    SKE["SCP SKE"] --> CNI_Q{"현재 CNI 플러그인?"}
    CNI_Q -->|"Flannel (기본)"| FLANNEL["Flannel + eBPF"]
    CNI_Q -->|"Calico"| CALICO["Calico + eBPF"]
    FLANNEL --> PIXIE["Pixie 또는 Tetragon\n(CNI 독립적 — 권장)"]
    CALICO --> ALL["모든 eBPF 도구 호환"]
```

> **주의**: Cilium은 CNI 교체가 필요합니다. SCP SKE에서 Cilium을 기본 CNI로 사용하는 경우에만 Hubble 완전 활용 가능.

### 2.3 특권 컨테이너 제약사항

SCP 보안 정책: `privileged: true` 금지

| 도구 | 특권 컨테이너 필요 여부 | 대안 |
|------|----------------------|------|
| Cilium/Hubble | 기본 필요 | `capabilities` 기반 세밀 권한 설정 가능 |
| Pixie | 필요 (Stirling Engine) | `BPF` capability만으로 동작 가능 (v0.12+) |
| Tetragon | 불필요 | ✅ SCP 정책 완전 호환 |
| Falco eBPF | 불필요 (eBPF 모드) | ✅ SCP 정책 완전 호환 |

---

## 3. 주요 도구 비교

### 3.1 Cilium / Hubble

```yaml
# 특징
용도: CNI + 네트워크 정책 + 가시성
라이선스: Apache 2.0
이미지: quay.io/cilium/cilium → registry.example.com/cilium/cilium 미러링 필요
SCP 호환: 🟡 CNI 교체 필요, 특권 권한 일부 필요

# 장점
- L7 프로토콜 완전 가시성 (HTTP, gRPC, Kafka)
- Hubble UI로 실시간 서비스 맵 확인
- 네트워크 정책과 모니터링 통합

# 단점
- SKE 기본 CNI 교체 필요 (중단 발생)
- SCP SKE Managed CNI와 충돌 가능성
```

### 3.2 Pixie

```yaml
용도: K8s 자동 관측성 (APM, 프로파일링, 서비스 맵)
라이선스: Apache 2.0
이미지: registry.example.com/pixie-oss/ 미러링 필요
SCP 호환: 🟡 BPF capability 필요, 특권 불필요 (v0.12+)

# 장점
- 코드 수정 없이 자동 APM
- SQL 쿼리, HTTP 헤더 캡처
- Grafana 연동 용이

# 단점
- 클라우드 의존성 (Pixie Cloud) → 셀프호스팅 필요
- 메모리 사용량 높음 (노드당 2GB+)
```

### 3.3 Tetragon (Cilium Security Observability)

```yaml
용도: 런타임 보안 감사, syscall 모니터링
라이선스: Apache 2.0
이미지: quay.io/cilium/tetragon → registry.example.com 미러링
SCP 호환: ✅ privileged 불필요, capabilities만으로 동작

# 장점
- SCP 보안 정책 완전 호환 (non-root, non-privileged)
- 프로세스 실행, 파일 접근, 네트워크 연결 실시간 감사
- Falco 대체제로 활용 가능
- Prometheus 메트릭 네이티브 지원

# 단점
- 네트워크 L7 가시성 미지원 (syscall 수준만)
- Cilium 없이도 동작하나 일부 기능 제한
```

### 3.4 도구 선택 매트릭스

| 기준 | Cilium/Hubble | Pixie | Tetragon |
|------|:---:|:---:|:---:|
| SCP 보안 정책 호환 | 🟡 | 🟡 | ✅ |
| CNI 독립성 | ❌ | ✅ | ✅ |
| 네트워크 L7 가시성 | ✅ | ✅ | ❌ |
| 보안 감사 (syscall) | 🟡 | ❌ | ✅ |
| 운영 복잡도 | 높음 | 중간 | 낮음 |
| **종합 권장** | — | 2순위 | **1순위** |

---

## 4. SCP 제약사항 내 적용 방안

### 4.1 Tetragon 적용 (권장)

```yaml
# cluster-services/tetragon/helm-values.yaml (예시)
tetragon:
  image:
    repository: registry.example.com/cilium/tetragon
    tag: "1.2.0"

  # SCP 보안 정책 준수
  securityContext:
    runAsNonRoot: false  # eBPF 로드를 위해 root 필요 (컨테이너 실행)
    privileged: false    # ✅ privileged 불필요
    capabilities:
      add:
        - BPF
        - PERFMON
        - NET_ADMIN

  # 메트릭 수집
  prometheus:
    enabled: true
    port: 2112
    serviceMonitor:
      enabled: true
```

### 4.2 이미지 미러링 절차

```bash
# 1. 이미지 목록 (registry.example.com 미러링 대상)
IMAGES=(
  "quay.io/cilium/tetragon:1.2.0"
  "quay.io/cilium/tetragon-operator:1.2.0"
)

# 2. 미러링 스크립트
for img in "${IMAGES[@]}"; do
  src_tag="${img##*/}"
  harbor_repo="registry.example.com/cilium/${src_tag}"
  docker pull "$img"
  docker tag "$img" "$harbor_repo"
  docker push "$harbor_repo"
done
```

### 4.3 TracingPolicy 예시 (SCP 보안 감사)

```yaml
# Tetragon TracingPolicy — SCP 환경 보안 이벤트 감사
apiVersion: cilium.io/v1alpha1
kind: TracingPolicy
metadata:
  name: scp-security-audit
spec:
  kprobes:
    # 민감 파일 접근 감지
    - call: "security_file_open"
      syscall: false
      args:
        - index: 0
          type: "file"
      selectors:
        - matchArgs:
            - index: 0
              operator: "Prefix"
              values:
                - "/etc/kubernetes"
                - "/var/run/secrets"
                - "/proc/1"
```

### 4.4 SignOz 연동 (현재 모니터링 스택)

```mermaid
graph LR
    TETRA["Tetragon\n(eBPF 이벤트)"] --> OC["OpenTelemetry\nCollector"]
    OC --> SIGNOZ["SigNoz\n(현재 모니터링 스택)"]
    OC --> PROM["Prometheus\n(메트릭)"]
    SIGNOZ --> GRAF["Grafana\n대시보드"]
```

---

## 5. 도입 권고사항

### 5.1 단계별 도입 계획

| 단계 | 시기 | 내용 |
|------|------|------|
| **Phase 1** | 2026-Q2 | Tetragon dev 환경 PoC (보안 감사 TracingPolicy) |
| **Phase 2** | 2026-Q3 | Tetragon staging 도입 + SigNoz 연동 |
| **Phase 3** | 2026-Q4 | Pixie 성능 프로파일링 PoC (dev 환경) |
| **Phase 4** | 2027-Q1 | 전체 환경 통합 모니터링 완성 |

### 5.2 즉시 시작 가능 항목

- **Tetragon**: SCP 보안 정책 완전 호환, 최소 변경으로 도입 가능
- **기존 SigNoz 활용**: OTEL Collector를 통한 Tetragon 이벤트 수집

---

## 관련 문서

- [cluster-services/monitoring/signoz/](../../cluster-services/monitoring/signoz/) — 현재 모니터링 스택
- [docs/SECURITY.md](../SECURITY.md) — 보안 정책
- [docs/architecture/security-architecture.md](../architecture/security-architecture.md)
