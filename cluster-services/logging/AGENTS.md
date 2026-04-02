<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# logging

## Purpose

로그 수집 및 분석 스택을 관리합니다.
Fluent Bit/Fluentd를 통해 클러스터 로그를 수집하고, 중앙 저장소(Elasticsearch/SigNoz)로 전송합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `namespace.yaml` | logging 네임스페이스 |
| `kustomization.yaml` | 리소스 목록 |

## For AI Agents

### Working In This Directory

1. **로그 수집 설정**: 별도의 값 파일에서:
   - 수집 대상 (stdout, syslog, metrics 등)
   - 백엔드 설정 (Elasticsearch, S3, SigNoz 등)
   - 필터 및 파서 설정

2. **SigNoz 연동**: 애플리케이션 로그를 SigNoz로 직접 전송하려면:
   ```yaml
   - name: my-app
     image: my-app:v1.0
     env:
       - name: OTEL_EXPORTER_OTLP_ENDPOINT
         value: "http://signoz-otel-collector.monitoring:4318"
   ```

### Common Patterns

**로그 수집 도구**:
- Fluent Bit: 경량 에이전트 (DaemonSet)
- Fluentd: 기능 풍부한 수집기 (선택적)

**백엔드**:
- SigNoz: 통합 옵저버빌리티 (권장)
- Elasticsearch: 고성능 로그 저장소 (선택)
- S3: 장기 아카이브 (선택)

## Dependencies

### Internal

- **monitoring/signoz**: 로그 저장 및 분석 (OTLP HTTP 8888)
- **network-policies**: logging 네임스페이스 트래픽 제어
- **namespaces**: logging 네임스페이스 사전 생성

### External

- **SCP Object Storage**: 로그 장기 아카이브 (선택)

## Service Integration Points

**애플리케이션 로그**:
- stdout/stderr → Fluent Bit → SigNoz (또는 다른 백엔드)

**시스템 로그**:
- kubelet, API Server 로그 수집 (선택)

**감사 로그**:
- Kubernetes API 감사 로그 (선택)

## Common Issues & Solutions

**로그 수집 부족**
```bash
# Fluent Bit/Fluentd Pod 상태 확인
kubectl get pods -n logging

# 수집기 로그 확인
kubectl logs -n logging -l app=fluent-bit --tail=50
```

**SigNoz로 로그 전송 실패**
```bash
# SigNoz 접근 가능 여부 확인
kubectl run test --rm -it --image=curl -- \
  curl -s http://signoz-otel-collector.monitoring:4318/health

# NetworkPolicy에서 logging → monitoring 허용 확인
kubectl describe networkpolicy allow-monitoring -n logging
```

**로그 크기 증가로 스토리지 부족**
```bash
# 보존 정책 확인 (SigNoz의 retention_days)
# 오래된 로그 정리 또는 S3 아카이브로 이동

# PVC 용량 확장 (필요 시)
kubectl patch pvc {pvc명} -n logging \
  -p '{"spec":{"resources":{"requests":{"storage":"500Gi"}}}}'
```

**특정 Pod 로그 미수집**
```bash
# Pod 레이블 또는 네임스페이스 확인
kubectl get pod {pod명} -n {ns} --show-labels

# Fluent Bit 필터 규칙 확인 (ConfigMap)
kubectl get configmap -n logging | grep fluent
```
