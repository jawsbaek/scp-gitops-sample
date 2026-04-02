# 런북: 데이터베이스 장애 전환

---

| 항목 | 내용 |
|------|------|
| 마지막 검토일 | 2026-03-09 |
| 소요 시간 예상 | 자동 장애 전환: 2~5분 / 수동: 15~30분 |
| 위험 수준 | 🔴 높음 — 데이터 일관성 및 서비스 가용성 영향 |
| 담당 역할 | Database Engineer / Platform Engineer |

---

## 사전 확인 체크리스트

절차 시작 전 아래 항목을 모두 확인하십시오.

- [ ] SCP 콘솔에서 DB 인스턴스 현재 상태 확인 (Primary/Standby 구분)
  - https://console.scp.samsungsds.com → Database 서비스
- [ ] DB 엔드포인트 정보 확인
  ```bash
  # Kubernetes Secret에서 현재 DB 엔드포인트 확인
  kubectl get secret db-credentials -n <namespace> -o jsonpath='{.data.host}' | base64 -d
  ```
- [ ] 애플리케이션 현재 DB 연결 상태 확인
  ```bash
  # 애플리케이션 로그에서 DB 연결 오류 여부 확인
  kubectl logs -n <namespace> deploy/<app-name> --since=10m | grep -i "database\|connection\|error" | tail -20
  ```
- [ ] Vault(OpenBao)가 정상 동작 중인지 확인 (dynamic secret 갱신 필요)
  ```bash
  kubectl exec -n vault openbao-0 -- vault status 2>/dev/null | grep -E "Sealed|HA Status"
  ```
- [ ] 최근 DB 백업 완료 시각 확인 (SCP 콘솔에서 확인)
- [ ] **prod 환경**: 변경 관리(Change Management) 승인 완료 여부 확인

---

## SCP 관리형 DB 장애 시

SCP RDS는 자동 장애 전환(Failover) 기능 제공.
Primary 장애 시 Standby가 자동으로 Primary로 승격.

### 자동 장애 전환 모니터링

```bash
# SCP CLI로 DB 인스턴스 상태 확인
scp rds describe --instance-id <db-instance-id> --region kr-west1

# 자동 전환 완료까지 약 2~5분 소요 — 아래 명령으로 확인
watch -n 10 "scp rds describe --instance-id <db-instance-id> --region kr-west1 | grep -E 'status|endpoint'"
```

### 자동 장애 전환 후 즉시 확인

```bash
# 새 Primary 엔드포인트 확인
scp rds describe --instance-id <db-instance-id> --region kr-west1 \
  --query 'endpoint' --output text

# 애플리케이션이 새 엔드포인트로 연결 중인지 확인
kubectl logs -n <namespace> deploy/<app-name> --since=5m | grep -i "connect"
```

---

## 수동 장애 전환 절차

**위험 수준**: 🔴 높음 — 진행 중인 트랜잭션 손실 가능

1. SCP 콘솔 → Database 서비스 → 해당 DB 인스턴스 선택
2. "Failover" 버튼 클릭 또는 SCP CLI 사용

```bash
# SCP CLI (설치된 경우)
scp rds failover --instance-id <db-instance-id> --region kr-west1
```

### 수동 장애 전환 전 트랜잭션 정리

```bash
# 애플리케이션 트래픽 임시 차단 (신규 DB 쓰기 방지)
kubectl scale deployment/<app-name> -n <namespace> --replicas=0

# 대기 중인 트랜잭션 완료 대기 (약 30초)
sleep 30

# 장애 전환 실행
scp rds failover --instance-id <db-instance-id> --region kr-west1
```

### 롤백 절차

수동 장애 전환 후 문제 발생 시 원복:

```bash
# Standby(구 Primary)로 재전환
scp rds failover --instance-id <db-instance-id> --region kr-west1

# 애플리케이션 재시작
kubectl scale deployment/<app-name> -n <namespace> --replicas=<original-count>

# ESO Secret 강제 갱신 (엔드포인트 원복)
kubectl annotate externalsecret db-credentials -n <namespace> \
  force-sync=$(date +%s) --overwrite
```

---

## 애플리케이션 연결 복구

DB Endpoint 변경 시 Vault dynamic secret rotation으로 자동 갱신:

```bash
# Vault DB secret rotation 확인
kubectl exec -n vault openbao-0 -- vault read scp/data/apps/<env>/database

# ESO Secret 강제 갱신
kubectl annotate externalsecret db-credentials -n <namespace> \
  force-sync=$(date +%s) --overwrite
```

### DB 자격증명 수동 갱신 (ESO 미동작 시)

```bash
# Vault에서 새 자격증명 발급
NEW_CREDS=$(kubectl exec -n vault openbao-0 -- \
  vault read -format=json database/creds/<db-role-name>)

# Secret 직접 업데이트
kubectl create secret generic db-credentials \
  --from-literal=username=$(echo $NEW_CREDS | jq -r '.data.username') \
  --from-literal=password=$(echo $NEW_CREDS | jq -r '.data.password') \
  --from-literal=host=<new-db-endpoint> \
  --from-literal=port=5432 \
  --from-literal=dbname=<database-name> \
  -n <namespace> \
  --dry-run=client -o yaml | kubectl apply -f -

# 애플리케이션 재시작으로 새 자격증명 로드
kubectl rollout restart deployment/<app-name> -n <namespace>
```

### 롤백 절차 (연결 복구 실패 시)

```bash
# ESO가 잘못된 Secret을 동기화한 경우 직전 Secret으로 복원
kubectl rollout undo deployment/<app-name> -n <namespace>

# ExternalSecret 일시 중단 후 수동 Secret 적용
kubectl patch externalsecret db-credentials -n <namespace> \
  --type merge -p '{"spec":{"refreshInterval":"0"}}'
```

---

## 완료 검증

```bash
# DB 연결 정상 여부 확인 (애플리케이션 헬스체크)
kubectl get pods -n <namespace> | grep <app-name>

# 애플리케이션 로그에서 DB 연결 성공 확인
kubectl logs -n <namespace> deploy/<app-name> --since=5m | \
  grep -i "connect\|ready\|listening" | tail -10

# DB 엔드포인트가 올바른지 확인
kubectl get secret db-credentials -n <namespace> -o jsonpath='{.data.host}' | \
  base64 -d && echo ""

# DB 쓰기/읽기 동작 확인 (애플리케이션 API 호출)
curl -s https://<app-endpoint>/health/db | jq .

# SCP 콘솔에서 새 Primary 동기화 상태 확인 (Standby 재구성 완료 여부)
scp rds describe --instance-id <db-instance-id> --region kr-west1 \
  --query 'replicationStatus' --output text
```

---

## 비상 연락처

| 역할 | 연락처 |
|------|--------|
| SCP DB 지원팀 | support@samsungsds.com |
| DBA 온콜 | 내부 슬랙 `#dba-oncall` |
| SCP 콘솔 | https://console.scp.samsungsds.com |
