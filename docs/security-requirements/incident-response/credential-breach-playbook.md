# 자격 증명 침해 대응 플레이북

> 분류: **P1 - 치명** | 대응 시간: **즉시**
> 이 문서는 자격 증명 유출 발생 시 대응 절차를 단계별로 정의합니다.
> 인쇄본을 보안팀 비상 연락망과 함께 오프라인으로도 보관하세요.

---

## 트리거 조건

| 시나리오 | 탐지 방법 |
|----------|-----------|
| SCP Access Key / Secret Key 노출 의심 (GitHub, 로그, 외부 서비스) | TruffleHog 알람, 수동 발견, 제3자 신고 |
| GitLab CI/CD 시크릿 변수 노출 | GitLab 감사 로그, 파이프라인 로그 노출 |
| OpenBao/Vault 루트 토큰 유출 | Vault 감사 로그 이상 접근, 외부 공개 탐지 |
| 비인가 SCP API 호출 탐지 | SCP CloudTrail 이상 접근 알림 |
| Kubernetes 서비스 어카운트 토큰 노출 | 외부 공개 저장소 또는 로그에서 발견 |

---

## 시나리오 A: SCP API 키 (Access Key / Secret Key) 유출

### A-1. 즉시 차단 (목표: **탐지 후 15분 이내**)

```bash
# 1. 침해된 키 즉시 비활성화 (SCP CLI)
scp iam deactivate-access-key --access-key-id <KEY_ID>
# 또는 SCP 콘솔: IAM → 액세스 키 → 비활성화

# 2. 비활성화 확인
scp iam list-access-keys --user-name terraform-<env>
# Status: Inactive 확인
```

> 체크포인트 (15분): 키 비활성화 완료 여부 확인. 미완료 시 에스컬레이션.

### A-2. 조사 (목표: **15분 ~ 1시간**)

```bash
# 침해된 키로 수행된 모든 API 호출 조회
scp cloudtrail lookup-events \
  --lookup-attributes AttributeKey=AccessKeyId,AttributeValue=<KEY_ID> \
  --start-time <침해_의심_시각> \
  --end-time "$(date '+%Y-%m-%dT%H:%M:%SZ')" \
  --output json \
  > /tmp/breach-investigation-$(date +%Y%m%d%H%M).json

# 비인가 리소스 생성 여부 확인
scp cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=CreateVirtualServer \
  --start-time <침해_의심_시각>

# Object Storage 접근 로그 확인 (데이터 유출 여부)
scp cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=GetObject \
  --start-time <침해_의심_시각>
```

조사 체크리스트:
- [ ] 침해 범위 파악: 어떤 API가 호출되었는가?
- [ ] 비인가 리소스 생성/변경/삭제 여부 확인
- [ ] 데이터 유출 여부 확인 (Object Storage 접근 로그)
- [ ] 타 자격 증명 연쇄 침해 가능성 확인 (키 로테이션 이력 검토)
- [ ] 키가 커밋 이력에 포함된 경우: `git log --all -S "<KEY_ID>"` 로 커밋 특정

> 체크포인트 (1시간): 침해 범위 확정 및 임시 보고서 작성.

### A-3. 복구 (목표: **1시간 ~ 2시간**)

```bash
# 1. 새로운 키 발급
scp iam create-access-key --user-name terraform-<env>
# 출력된 AccessKeyId, SecretAccessKey 안전하게 보관

# 2. GitHub/GitLab Secrets 업데이트
# GitHub: Settings → Environments → <env> → Secrets → SCP_TF_ACCESS_KEY, SCP_TF_SECRET_KEY 갱신
# GitLab: Settings → CI/CD → Variables → 갱신

# 3. ~/.scpconf 또는 로컬 설정 업데이트 (영향 받은 개발자 전원)

# 4. 영향 받은 모든 환경 상태 검증 (Makefile 대신 직접 tofu 사용)
cd /path/to/environments && \
  AWS_ACCESS_KEY_ID="$SCP_TF_ACCESS_KEY" \
  AWS_SECRET_ACCESS_KEY="$SCP_TF_SECRET_KEY" \
  tofu plan -var-file=dev.tfvars

# 비인가로 생성된 리소스가 있는 경우 삭제
# scp virtualserver delete --server-id <비인가_리소스_ID>
```

> 체크포인트 (2시간): 새 키로 파이프라인 정상 동작 확인.

---

## 시나리오 B: GitLab CI/CD 시크릿 유출

### B-1. 즉시 차단 (목표: **탐지 후 15분 이내**)

```bash
# GitLab API로 해당 시크릿 변수 즉시 삭제
curl --request DELETE \
  --header "PRIVATE-TOKEN: <ADMIN_TOKEN>" \
  "https://git.example.com/api/v4/projects/<PROJECT_ID>/variables/<VARIABLE_KEY>"

# 또는 GitLab 콘솔: Settings → CI/CD → Variables → 해당 변수 삭제
```

- [ ] 노출된 시크릿이 SCP API 키인 경우: **시나리오 A 병행 수행**
- [ ] 노출된 시크릿이 DB 패스워드인 경우: 즉시 DB 패스워드 변경 및 기존 세션 강제 종료
- [ ] 노출된 시크릿이 Argo CD 토큰인 경우: Argo CD에서 해당 토큰 폐기

### B-2. 조사 (목표: **15분 ~ 1시간**)

```bash
# GitLab 감사 이벤트 조회 (시크릿 변수 접근 이력)
curl --header "PRIVATE-TOKEN: <ADMIN_TOKEN>" \
  "https://git.example.com/api/v4/audit_events?entity_type=Project&entity_id=<PROJECT_ID>"

# 파이프라인 로그에서 마스킹 실패 여부 확인
# GitLab UI: CI/CD → Pipelines → 해당 파이프라인 → Job 로그 확인
```

조사 체크리스트:
- [ ] 시크릿이 파이프라인 로그에 평문으로 출력되었는가? (마스킹 실패 여부)
- [ ] 어떤 파이프라인/Job에서 노출되었는가?
- [ ] 외부 공개 저장소에 로그가 캐시되었는가?
- [ ] 시크릿에 접근 가능한 계정 목록 확인 (`Reporter` 이상 권한 계정)

### B-3. 복구 (목표: **1시간 이내**)

```bash
# 새 시크릿 값으로 GitLab 변수 갱신
curl --request PUT \
  --header "PRIVATE-TOKEN: <ADMIN_TOKEN>" \
  --form "value=<NEW_SECRET>" \
  --form "masked=true" \
  --form "protected=true" \
  "https://git.example.com/api/v4/projects/<PROJECT_ID>/variables/<VARIABLE_KEY>"
```

- [ ] 모든 관련 변수 `masked = true`, `protected = true` 설정 재확인
- [ ] 노출된 로그가 있는 파이프라인 삭제 (가능한 경우)
- [ ] 영향 받은 파이프라인 재실행하여 정상 동작 확인

---

## 시나리오 C: OpenBao / Vault 루트 토큰 유출

> **루트 토큰 유출은 전체 시크릿 인프라가 침해된 것과 동일합니다. 즉각적인 에스컬레이션이 필요합니다.**

### C-1. 즉시 차단 (목표: **탐지 후 10분 이내**)

```bash
# 루트 토큰 즉시 폐기 (다른 유효한 토큰 또는 unseal 키 보유 필요)
vault token revoke <ROOT_TOKEN>

# 루트 토큰 폐기 확인
vault token lookup <ROOT_TOKEN>
# Error: permission denied 확인

# Vault 긴급 봉인 (모든 접근 차단)
vault operator seal
# 주의: 봉인 후 재가동 시 unseal 절차 필요 (키 분산 보관자 소집)
```

- [ ] CISO 및 인프라 담당자 즉시 호출 (전화 우선)
- [ ] 루트 토큰이 저장된 모든 위치 목록 파악 (금고, 비밀번호 관리자 등)

### C-2. 조사 (목표: **10분 ~ 45분**)

```bash
# Vault 감사 로그에서 루트 토큰 사용 이력 확인
# (Vault 감사 로그는 외부 저장소에 보관되어 있어야 함)
cat /var/log/vault/audit.log | \
  jq 'select(.auth.display_name == "root")' | \
  grep -A5 '"type":"request"'

# 루트 토큰으로 수행된 정책 변경, 시크릿 접근 확인
vault audit list
vault policy list
vault secrets list
```

조사 체크리스트:
- [ ] 루트 토큰이 언제부터 유출되었는가? (커밋 이력, 로그 확인)
- [ ] 루트 토큰으로 어떤 작업이 수행되었는가? (정책 변경, 시크릿 조회)
- [ ] Vault에 저장된 모든 시크릿이 침해되었다고 가정하고 대응
- [ ] Vault AppRole, K8s Auth 등 다른 인증 방식 자격 증명도 로테이션 필요

### C-3. 복구 (목표: **1시간 ~ 4시간**)

```bash
# Vault 재가동 및 새 루트 토큰 생성
# 1. unseal 키 보관자 소집 (임계값 충족 필요, 예: 3/5)
vault operator unseal <UNSEAL_KEY_1>
vault operator unseal <UNSEAL_KEY_2>
vault operator unseal <UNSEAL_KEY_3>

# 2. 기존 루트 토큰 없이 새 루트 토큰 생성 (init 방식)
vault operator generate-root -init
# OTP 생성 후 unseal 키 보관자들이 각자의 키를 제공
vault operator generate-root -otp=<OTP>

# 3. 모든 AppRole 시크릿 ID 로테이션
vault write -force auth/approle/role/<ROLE_NAME>/secret-id

# 4. Kubernetes 인증 토큰 재발급 (K8s Auth)
kubectl delete secret vault-auth -n vault
kubectl create secret generic vault-auth \
  --from-literal=token=$(kubectl get serviceaccount vault-auth -o jsonpath='{.secrets[0].name}')
```

- [ ] Vault에 저장된 모든 SCP API 키, DB 패스워드, TLS 인증서 로테이션
- [ ] Vault 정책 무결성 검증 (`vault policy read` 전체 검토)
- [ ] 새 루트 토큰은 오프라인 금고에만 보관하고 일상 운영에 절대 사용 금지

---

## 공통 사후 처리 (목표: **인시던트 종료 후 24시간 이내**)

- [ ] 인시던트 보고서 초안 작성 → `security-evidence/audit-logs/incident-YYYYMMDD-<type>.md`에 보관
- [ ] 침해 경로 원인 분석 및 재발 방지 조치 목록 작성
- [ ] 영향 받은 팀 및 경영진 보고 (CISO, CTO)
- [ ] 데이터 유출 확인 시: KISA 신고 (72시간 내), 법무팀 협의
- [ ] 재발 방지 조치 이행 일정 수립

---

## 에스컬레이션

| 상황 | 에스컬레이션 대상 | 시간 기준 |
|------|----------------|-----------|
| 데이터 유출 확인 | CISO → 법무팀 → KISA 신고 | 발견 즉시 / 신고 72시간 내 |
| 프로덕션 리소스 영향 | CTO, 서비스 운영팀 | 발견 즉시 |
| 규제 위반 가능성 (개인정보 포함) | 컴플라이언스팀, 법무팀 | 발견 30분 내 |
| OpenBao/Vault 루트 토큰 유출 | CISO + 전체 인프라팀 즉시 소집 | 발견 즉시 |
| 광범위한 서비스 장애 | 전사 인시던트 대응팀 가동 | 발견 즉시 |

---

## 사후 분석 (Post-mortem) 템플릿

아래 내용을 복사하여 `security-evidence/audit-logs/postmortem-YYYYMMDD.md`로 저장합니다.

```markdown
# 인시던트 사후 분석 보고서

## 기본 정보

| 항목 | 내용 |
|------|------|
| 인시던트 ID | INC-YYYYMMDD-001 |
| 발생 일시 | YYYY-MM-DD HH:MM (KST) |
| 탐지 일시 | YYYY-MM-DD HH:MM (KST) |
| 종료 일시 | YYYY-MM-DD HH:MM (KST) |
| 탐지까지 소요 시간 (MTTD) | N분 |
| 대응 완료까지 소요 시간 (MTTR) | N시간 |
| 심각도 | P1 / P2 / P3 |
| 작성자 | |
| 검토자 | CISO |

## 인시던트 요약

[2~3문장으로 무슨 일이 일어났는지, 어떻게 탐지했는지, 어떻게 해결했는지 요약]

## 타임라인

| 시각 (KST) | 이벤트 | 대응자 |
|------------|--------|--------|
| HH:MM | 이상 징후 최초 탐지 | |
| HH:MM | 보안팀 인지 | |
| HH:MM | 자격 증명 비활성화 완료 | |
| HH:MM | 침해 범위 파악 완료 | |
| HH:MM | 복구 조치 완료 | |
| HH:MM | 서비스 정상화 확인 | |

## 근본 원인 분석 (5 Whys)

1. **왜** 자격 증명이 유출되었는가?
   → [답변]
2. **왜** 그런 상황이 발생했는가?
   → [답변]
3. **왜** 예방하지 못했는가?
   → [답변]
4. **왜** 탐지가 늦었는가?
   → [답변]
5. **왜** 해당 통제 체계가 미흡했는가?
   → [답변]

## 영향 범위

- 영향 받은 환경: dev / staging / prod
- 영향 받은 리소스: [목록]
- 데이터 유출 여부: 있음 / 없음 / 조사중
- 서비스 중단 시간: N분

## 잘한 점 (What went well)

- [대응 과정에서 효과적이었던 것]

## 개선 필요 사항 (What could be improved)

- [대응 과정의 미흡했던 점]

## 재발 방지 조치

| 조치 항목 | 담당자 | 완료 기한 | 상태 |
|-----------|--------|-----------|------|
| [예: 시크릿 스캐너 CI 단계 추가] | | YYYY-MM-DD | 미착수 |
| [예: 키 로테이션 자동화 구현] | | YYYY-MM-DD | 미착수 |
| [예: Vault 동적 자격 증명 도입] | | YYYY-MM-DD | 미착수 |

## 참고 자료

- 인시던트 CloudTrail 로그: `security-evidence/audit-logs/cloudtrail-YYYYMMDD.json`
- 대응 중 발생한 커뮤니케이션 로그: [Slack 채널 링크 또는 첨부]
```
