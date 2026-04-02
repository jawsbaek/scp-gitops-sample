<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 -->

# scripts/day2/ — 운영 및 유지보수 자동화

## Purpose

클러스터 배포 후(Day 2) 일상 운영, 백업, 시크릿 로테이션, 헬스 체크를 자동화하는 스크립트입니다.
주기적으로 실행되거나 CronJob으로 스케줄링되는 작업들을 포함합니다.

## Key Files

| 파일 | 역할 | 실행 빈도 | 담당자 |
|------|------|----------|--------|
| `backup-vault.sh` | OpenBao 백업 | 주 1회 (금요일) | DevOps |
| `rotate-secrets.sh` | DB, API 시크릿 로테이션 | 월 1회 (1일) | Security |
| `cluster-health-check.sh` | 클러스터 리소스·Pod 상태 점검 | 일 1회 (09:00 KST) | Monitoring |

## For AI Agents

### Working In This Directory

**실행 명령어:**

```bash
# 시크릿 백업
./scripts/day2/backup-vault.sh

# 시크릿 로테이션
export NEW_DB_PASSWORD="NewSecurePassword123!"
./scripts/day2/rotate-secrets.sh

# 클러스터 헬스 체크
./scripts/day2/cluster-health-check.sh

# CronJob으로 스케줄링 (K8s 내)
kubectl apply -k cluster-services/day2-cronjobs/overlays/dev
```

### Testing Requirements

**스크립트 검증:**

```bash
# 드라이런 모드 (실제 변경 없이)
./scripts/day2/backup-vault.sh --dry-run

# 특정 환경 대상
ENV=staging ./scripts/day2/cluster-health-check.sh
```

**정책 준수:**

- [ ] 모든 스크립트가 멱등적 (여러 번 실행해도 안전)
- [ ] 백업 전 기존 백업 검증
- [ ] 로테이션 전 이전 시크릿 저장
- [ ] 헬스 체크 실패 시 알림 설정

### Common Patterns

**1. 백업 (backup-vault.sh)**

```bash
# OpenBao 백업 파일 생성
backup_dir="/tmp/vault-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$backup_dir"

# 모든 시크릿 경로 백업
bao kv list secret/ | while read path; do
  bao kv get -format=json "secret/$path" > "$backup_dir/$path.json"
done

# S3에 업로드 (정책 기반)
aws s3 cp "$backup_dir" \
  "s3://scp-backups/vault/$(date +%Y/%m/%d)/" \
  --recursive
```

**2. 시크릿 로테이션 (rotate-secrets.sh)**

```bash
# 1. DB 비밀번호 변경 (SCP RDS API 호출)
scp_rds_api_call "change_password" \
  --instance-id="itop-db" \
  --new-password="$NEW_DB_PASSWORD"

# 2. OpenBao 시크릿 업데이트
bao kv put "secret/prod/db/itop" \
  password="$NEW_DB_PASSWORD"

# 3. 배포된 Pod 재시작 (External Secrets와 동기화)
kubectl rollout restart deployment/itop \
  -n itop
```

**3. 헬스 체크 (cluster-health-check.sh)**

```bash
# Pod 상태 확인
kubectl get pods --all-namespaces | grep -v Running

# 노드 상태 확인
kubectl get nodes

# PVC 상태 확인
kubectl get pvc --all-namespaces | grep -v Bound

# 실패 시 알림
if [ $failed -gt 0 ]; then
  send_alert "Cluster Health Check Failed: $failed issues"
fi
```

## 정책

**백업 정책:**

- OpenBao 백업은 주 1회 (금요일 22:00 KST)
- 백업 보관 기간: 최소 90일
- 백업 암호화: AES-256
- 백업 검증: 월 1회 복구 테스트

**로테이션 정책:**

- DB 비밀번호: 월 1회
- API 토큰: 분기 1회
- TLS 인증서: cert-manager 자동 갱신
- 로테이션 후 기존 비밀번호 90일 보관 (롤백용)

**헬스 체크 정책:**

- 실행 주기: 일 1회 (09:00 KST)
- 타임아웃: 5분
- 실패 알림: Slack (critical) / PagerDuty (emergency)
- 점검 항목:
  - Pod 상태 (ImagePullBackOff, CrashLoopBackOff)
  - 노드 상태 (NotReady, MemoryPressure)
  - PVC 바인딩 상태
  - CPU/메모리 사용률 (threshold: 80%)

## Dependencies

| 도구 | 역할 |
|------|------|
| `bao` (OpenBao CLI) | 시크릿 백업/로테이션 |
| `kubectl` | K8s 클러스터 점검 |
| `aws` CLI | S3 백업 업로드 |
| `jq` | JSON 파싱 |
| `curl` | SCP API 호출 |

## 스크립트 추가 시 체크리스트

- [ ] 멱등성 보장 (여러 번 실행 안전)
- [ ] 실패 시 명확한 에러 메시지 + 종료 코드
- [ ] 사전 검증 (kubeconfig, 인증서, 필수 도구)
- [ ] 로깅: 시작/종료/실패 로그
- [ ] 알림 통합: 실패/경고 시 Slack/PagerDuty
- [ ] 모니터링: Prometheus 메트릭 수집 (선택)
- [ ] 감사 로그: 변경 사항 기록 (로테이션의 경우)

## 참고 자료

- `../AGENTS.md` — 부트스트랩 스크립트
- `../lib/AGENTS.md` — 공용 라이브러리 함수
- `.../../cluster-services/day2-cronjobs/` — CronJob 매니페스트
