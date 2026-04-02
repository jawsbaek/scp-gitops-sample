# 런북: 인증서 수동 갱신

---

| 항목 | 내용 |
|------|------|
| 마지막 검토일 | 2026-03-09 |
| 소요 시간 예상 | 15분 ~ 1시간 (CA 교체 시 최대 3시간) |
| 위험 수준 | 🟡 중간 — CA 교체 시 🔴 높음 |
| 담당 역할 | Platform Engineer / Security Engineer |

---

## 사전 확인 체크리스트

절차 시작 전 아래 항목을 모두 확인하십시오.

- [ ] kubectl 컨텍스트가 올바른 클러스터를 가리키는지 확인
  ```bash
  kubectl config current-context
  ```
- [ ] cert-manager Pod가 정상 동작 중인지 확인
  ```bash
  kubectl get pods -n cert-manager
  ```
- [ ] 현재 인증서 전체 목록 및 만료일 스냅샷 저장
  ```bash
  kubectl get certificate -A -o wide > /tmp/cert-snapshot-$(date +%Y%m%d%H%M%S).txt
  cat /tmp/cert-snapshot-*.txt
  ```
- [ ] CA 인증서 교체 시 — 기존 CA Secret 백업 완료 여부 확인
  ```bash
  kubectl get secret scp-ca-secret -n cert-manager -o yaml > /tmp/scp-ca-backup-$(date +%Y%m%d%H%M%S).yaml
  echo "백업 파일 크기: $(wc -c < /tmp/scp-ca-backup-*.yaml) bytes"
  ```
- [ ] 영향받는 서비스 목록 파악 (인증서를 사용하는 Ingress/Service)
  ```bash
  kubectl get ingress -A -o jsonpath='{range .items[*]}{.metadata.namespace}/{.metadata.name}: {.spec.tls[*].secretName}{"\n"}{end}'
  ```

---

## cert-manager 자동 갱신 확인

```bash
# 인증서 상태 확인
kubectl get certificate -A

# 만료 임박 인증서 (30일 이내)
kubectl get certificate -A -o json | \
  jq '.items[] | select(.status.notAfter) |
  {name: .metadata.name, ns: .metadata.namespace, expiry: .status.notAfter}'
```

### 자동 갱신 상태 심층 확인

```bash
# cert-manager 컨트롤러 로그에서 갱신 이벤트 확인
kubectl logs -n cert-manager deploy/cert-manager --since=1h | grep -E "(Renew|Expired|Error)"

# CertificateRequest 상태 확인
kubectl get certificaterequest -A

# Order/Challenge 상태 확인 (ACME 사용 시)
kubectl get order -A
kubectl get challenge -A
```

---

## 수동 갱신 강제 실행

**위험 수준**: 🟢 낮음 — 기존 인증서가 유효한 상태에서 갱신

```bash
# CertificateRequest 삭제로 재발급 트리거
kubectl delete certificaterequest -n <namespace> <cert-name>

# 또는 cert-manager annotate로 갱신 트리거
kubectl annotate certificate <cert-name> -n <namespace> \
  cert-manager.io/issuer-name=scp-ca-issuer --overwrite
```

### 갱신 진행 상황 모니터링

```bash
# 갱신 이벤트 실시간 확인
kubectl get events -n <namespace> --field-selector reason=Issuing -w

# 인증서 갱신 완료 대기
kubectl wait certificate/<cert-name> -n <namespace> \
  --for=condition=Ready --timeout=300s
```

### 롤백 절차

갱신 후 문제가 발생한 경우:

```bash
# 이전에 백업한 인증서 Secret 복원
# (사전 확인 체크리스트에서 백업 필요)
kubectl apply -f /tmp/cert-backup-<namespace>-<cert-name>-<timestamp>.yaml

# 애플리케이션 재시작으로 새 인증서 로드
kubectl rollout restart deployment/<app-name> -n <namespace>
```

### 완료 검증

```bash
# 인증서 Ready 상태 확인
kubectl get certificate <cert-name> -n <namespace> -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}'

# 새 만료일 확인
kubectl get certificate <cert-name> -n <namespace> -o jsonpath='{.status.notAfter}'

# 실제 TLS 연결 테스트
openssl s_client -connect <service-host>:443 -servername <service-host> </dev/null 2>/dev/null | \
  openssl x509 -noout -dates
```

---

## CA 인증서 교체 (연간)

**위험 수준**: 🔴 높음 — 클러스터 전체 인증서 체인 영향

> **주의**: CA 교체 시 모든 leaf 인증서가 즉시 재발급되므로, 유지보수 윈도우를 확보하고 진행하십시오.

### 사전 작업: 기존 CA 완전 백업

```bash
# 기존 CA Secret 백업
kubectl get secret scp-ca-secret -n cert-manager -o yaml > scp-ca-backup.yaml

# CA 인증서 내용 확인 및 기록
kubectl get secret scp-ca-secret -n cert-manager -o jsonpath='{.data.tls\.crt}' | \
  base64 -d | openssl x509 -noout -text | grep -E "(Subject|Issuer|Not After)"
```

### 교체 절차

```bash
# CA Certificate 삭제 후 재생성
kubectl delete certificate scp-ca -n cert-manager
kubectl apply -f cluster-services/cert-manager/cluster-issuer-selfsigned.yaml

# CA 재생성 완료 대기
kubectl wait certificate/scp-ca -n cert-manager --for=condition=Ready --timeout=120s

# ClusterIssuer가 새 CA를 참조하는지 확인
kubectl get clusterissuer scp-ca-issuer -o jsonpath='{.status.conditions[*].message}'
```

### CA 교체 후 leaf 인증서 일괄 갱신

```bash
# 모든 인증서 강제 재발급 트리거 (네임스페이스별 실행)
for ns in $(kubectl get certificate -A -o jsonpath='{range .items[*]}{.metadata.namespace}{"\n"}{end}' | sort -u); do
  for cert in $(kubectl get certificate -n $ns -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}'); do
    echo "갱신 트리거: $ns/$cert"
    kubectl delete certificaterequest -n $ns \
      $(kubectl get certificaterequest -n $ns -l cert-manager.io/certificate-name=$cert -o jsonpath='{.items[0].metadata.name}') \
      2>/dev/null || true
  done
done
```

### 롤백 절차

CA 교체 후 심각한 문제 발생 시:

```bash
# 백업된 CA Secret 복원
kubectl apply -f scp-ca-backup.yaml

# ClusterIssuer 재적용
kubectl apply -f cluster-services/cert-manager/cluster-issuer-selfsigned.yaml

# 영향받은 애플리케이션 재시작
kubectl rollout restart deployment -n <affected-namespace>
```

### 완료 검증

```bash
# 모든 인증서 Ready 상태 확인
kubectl get certificate -A | grep -v True

# 새 CA로 서명된 인증서인지 확인
kubectl get secret <cert-secret-name> -n <namespace> -o jsonpath='{.data.tls\.crt}' | \
  base64 -d | openssl x509 -noout -issuer

# 주요 서비스 TLS 연결 정상 여부 확인
for svc in service.example.internal git.example.com service.example.internal; do
  echo -n "$svc: "
  openssl s_client -connect $svc:443 -servername $svc </dev/null 2>/dev/null | \
    openssl x509 -noout -enddate 2>/dev/null || echo "연결 실패"
done
```

---

## 비상 연락처

| 역할 | 연락처 |
|------|--------|
| SCP 지원팀 | support@samsungsds.com |
| Security팀 온콜 | 내부 슬랙 `#security-oncall` |
