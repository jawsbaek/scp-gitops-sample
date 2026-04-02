# SCP GitOps 재해 복구 체크리스트

> **목적**: 장애 발생 시 빠른 복구를 위한 시나리오별 체크리스트
> **환경**: SCP kr-west1 (Primary) / kr-east1 (DR)
> **최종 수정**: 최초 작성

---

## 목차

1. [RTO/RPO 목표값](#1-rtorpo-목표값)
2. [연락 에스컬레이션 매트릭스](#2-연락-에스컬레이션-매트릭스)
3. [시나리오별 복구 체크리스트](#3-시나리오별-복구-체크리스트)
   - [S1: Vault/OpenBao 장애](#s1-vaultopenbao-장애)
   - [S2: ArgoCD 장애](#s2-argocd-장애)
   - [S3: SKE 클러스터 전체 장애](#s3-ske-클러스터-전체-장애)
   - [S4: 데이터베이스 장애](#s4-데이터베이스-장애)
   - [S5: SCP 리전 전체 장애](#s5-scp-리전-전체-장애)
   - [S6: GitLab 저장소 접근 불가](#s6-gitlab-저장소-접근-불가)
   - [S7: 보안 침해 (Secrets 노출)](#s7-보안-침해-secrets-노출)
4. [복구 후 공통 검증 절차](#4-복구-후-공통-검증-절차)
5. [백업 현황 및 복구 지점](#5-백업-현황-및-복구-지점)

---

## 1. RTO/RPO 목표값

> **RTO** (Recovery Time Objective): 서비스 복구까지 허용 최대 시간
> **RPO** (Recovery Point Objective): 데이터 손실 허용 최대 시간

| 환경 | 구성요소 | RTO | RPO | 비고 |
|------|----------|-----|-----|------|
| **prod** | 비즈니스 앱 | 1시간 | 15분 | SLA 핵심 |
| **prod** | 데이터베이스 | 30분 | 5분 | DBaaS 자동 백업 |
| **prod** | ArgoCD | 2시간 | N/A (Git이 source of truth) | |
| **prod** | Vault/OpenBao | 1시간 | 1시간 | 주간 백업 기준 |
| **staging** | 전체 | 4시간 | 1시간 | |
| **dev** | 전체 | 8시간 | 24시간 | 재구축 허용 |

---

## 2. 연락 에스컬레이션 매트릭스

```
[장애 감지]
    │
    ▼ (0~15분)
[1단계] 온콜 당번 엔지니어
    - 장애 확인 및 초기 대응
    - 장애 채널(#incident-alerts) 에 상황 공유
    │
    │ (15분 경과, 미해결)
    ▼
[2단계] 팀 리드 + 플랫폼 엔지니어
    - 원인 분석 및 복구 계획 수립
    - prod 영향 시 서비스 팀 사전 통보
    │
    │ (1시간 경과, RTO 위협)
    ▼
[3단계] 부서장 + SCP 기술지원 (1600-7000)
    - SCP 플랫폼 레벨 문제 여부 확인
    - DR 전환 여부 결정
    │
    │ (리전 전체 장애)
    ▼
[4단계] 경영진 보고 + DR 사이트 전환 실행
```

| 역할 | 연락처 등록 위치 | 비고 |
|------|----------------|------|
| 온콜 당번 | PagerDuty 로테이션 | 주간 교대 |
| 플랫폼 팀 리드 | Slack `#platform-team` | |
| SCP 기술지원 | SCP 콘솔 → 지원 티켓 | 24시간 |
| SCP 장애 현황 | SCP 상태 페이지 | 리전 장애 시 확인 |

---

## 3. 시나리오별 복구 체크리스트

### S1: Vault/OpenBao 장애

#### S1-A: Vault Sealed (재시작 후 봉인됨)

**예상 복구 시간**: 15분

```
[ ] 1. Vault 상태 확인
        kubectl exec -n vault openbao-0 -- vault status

[ ] 2. Unseal Key 위치 확인
        - 1차: 팀 안전 금고 (오프라인 보관)
        - 2차: SCP Object Storage (암호화 백업)
        - 경로: scp-bucket/vault-backups/vault-init-<ENV>.json.enc

[ ] 3. Unseal Key 3개 순차 입력
        kubectl exec -n vault openbao-0 -- vault operator unseal <key-1>
        kubectl exec -n vault openbao-0 -- vault operator unseal <key-2>
        kubectl exec -n vault openbao-0 -- vault operator unseal <key-3>

[ ] 4. Sealed: false 확인
        kubectl exec -n vault openbao-0 -- vault status | grep Sealed

[ ] 5. ESO 재동기화 (시크릿 자동 복원 대기 또는 강제 트리거)
        kubectl annotate externalsecret --all -n <namespace> \
          force-sync=$(date +%s)

[ ] 6. 영향받은 Pod 재시작 (환경변수 누락 시)
        kubectl rollout restart deploy -n <namespace>
```

#### S1-B: Vault 데이터 손실 (재설치 필요)

**예상 복구 시간**: 2시간

```
[ ] 1. Vault 재설치
        /usr/bin/make vault-init ENV=<env>

[ ] 2. 백업에서 시크릿 복원
        # 최근 백업 파일 확인
        /usr/bin/make backup-list ENV=<env>

        # 복원
        kubectl exec -n vault openbao-0 -- vault operator raft snapshot restore \
          /tmp/vault-backup.snap

[ ] 3. ESO ClusterSecretStore 재연결
        kubectl apply -f cluster-services/secrets/

[ ] 4. Vault 정책 재적용
        kubectl apply -f cluster-services/openbao/

[ ] 5. §4 공통 검증 수행
```

---

### S2: ArgoCD 장애

#### S2-A: ArgoCD Pod 장애 (재시작으로 해결 가능)

**예상 복구 시간**: 20분

```
[ ] 1. ArgoCD 컴포넌트 상태 확인
        kubectl get pods -n argocd

[ ] 2. 장애 컴포넌트 재시작
        kubectl rollout restart deploy/argocd-server -n argocd
        kubectl rollout restart deploy/argocd-application-controller -n argocd
        kubectl rollout restart deploy/argocd-repo-server -n argocd

[ ] 3. 재시작 완료 확인 (모든 Pod Running)
        kubectl get pods -n argocd -w

[ ] 4. UI 접근 확인
        kubectl port-forward svc/argocd-server -n argocd 8080:443
        # https://localhost:8080 접속 확인

[ ] 5. 앱 동기화 상태 확인
        argocd app list | grep -E "OutOfSync|Degraded"

[ ] 6. 이상 앱 수동 동기화
        argocd app sync <app-name>
```

#### S2-B: ArgoCD 완전 재설치 필요

**예상 복구 시간**: 1시간

```
[ ] 1. 현재 앱 상태 백업
        argocd app list -o json > /tmp/argocd-apps-backup.json
        kubectl get applications -n argocd -o yaml > /tmp/argocd-applications.yaml

[ ] 2. ArgoCD 완전 삭제
        kubectl delete namespace argocd

[ ] 3. ArgoCD 재설치
        export GITLAB_TOKEN=<token>
        /usr/bin/make argocd-install ENV=<env>

[ ] 4. App-of-Apps 재적용
        kubectl apply -f gitops-control-plane/apps/app-of-apps.yaml

[ ] 5. 앱 동기화 대기 (약 5분)
        argocd app wait app-of-apps --sync --timeout 300

[ ] 6. 모든 앱 동기화 확인
        argocd app list

[ ] 7. §4 공통 검증 수행
```

> 상세 절차: [runbooks/argocd-disaster-recovery.md](../runbooks/argocd-disaster-recovery.md)

---

### S3: SKE 클러스터 전체 장애

#### S3-A: 노드 장애 (일부 노드)

**예상 복구 시간**: 30분

```
[ ] 1. 장애 노드 확인
        kubectl get nodes
        kubectl describe node <node-name> | grep -A10 Conditions

[ ] 2. SCP 콘솔에서 VM 상태 확인
        - SCP 콘솔 → SKE → 노드 풀 → 해당 노드 상태

[ ] 3. 노드 drain (안전하게 Pod 이동)
        kubectl drain <node-name> --ignore-daemonsets --delete-emptydir-data

[ ] 4. SCP 콘솔에서 노드 재시작 또는 교체
        - VM 재시작: SCP 콘솔 → SKE → 노드 재시작
        - 노드 교체: 노드 풀 스케일 다운/업

[ ] 5. 새 노드 Ready 확인
        kubectl get nodes -w

[ ] 6. drain된 Pod 재스케줄 확인
        kubectl get pods -A | grep -v Running | grep -v Completed

[ ] 7. uncordon (필요 시)
        kubectl uncordon <node-name>
```

#### S3-B: 클러스터 전체 접근 불가

**예상 복구 시간**: 4시간 (SCP 지원 협력 필요)

```
[ ] 1. SCP 콘솔에서 SKE 클러스터 상태 확인
        - 클러스터 Health 상태
        - 컨트롤 플레인 상태

[ ] 2. kubeconfig 재발급
        # SCP 콘솔 → SKE → kubeconfig 다운로드
        # 또는
        /usr/bin/make get-kubeconfig ENV=<env>

[ ] 3. kubectl 연결 재확인
        kubectl cluster-info
        kubectl get nodes

[ ] 4. 클러스터 복구 불가 시 신규 클러스터 프로비저닝
        /usr/bin/make apply ENV=<env>
        # (tofu state에서 기존 클러스터 state rm 후 재생성)

[ ] 5. bootstrap 재실행
        /usr/bin/make bootstrap ENV=<env>

[ ] 6. ArgoCD 재설치 (S2-B 절차)

[ ] 7. Vault 재설치 (S1-B 절차)

[ ] 8. §4 공통 검증 수행
```

> 상세 절차: [runbooks/cluster-recovery.md](../runbooks/cluster-recovery.md)

---

### S4: 데이터베이스 장애

#### S4-A: DBaaS 자동 장애 전환 (SCP 관리형)

**예상 복구 시간**: 15분 (SCP DBaaS 자동 처리)

```
[ ] 1. SCP 콘솔에서 DB 상태 확인
        - DBaaS → 해당 인스턴스 상태
        - HA 구성 시 Standby → Primary 전환 여부

[ ] 2. 애플리케이션 DB 연결 상태 확인
        kubectl exec -n <app-ns> deploy/<app> -- \
          pg_isready -h <db-host> -p 5432

[ ] 3. DB 연결 실패 시 Pod 재시작 (연결 풀 초기화)
        kubectl rollout restart deploy/<app> -n <app-ns>

[ ] 4. 데이터 정합성 확인 (앱 레벨)
        # 최근 트랜잭션 로그 확인
        kubectl logs deploy/<app> -n <app-ns> --since=30m | grep -i "db\|sql\|error"
```

#### S4-B: 수동 복구 (백업 복원)

**예상 복구 시간**: 1~2시간

```
[ ] 1. 최근 백업 확인
        # SCP 콘솔 → DBaaS → 백업 목록

[ ] 2. 복원 시점 결정 (RPO 이내 최신 백업)

[ ] 3. SCP 콘솔에서 Point-in-Time Recovery 또는 스냅샷 복원

[ ] 4. 복원된 DB 연결 테스트
        kubectl exec -n <app-ns> deploy/<app> -- \
          psql -h <db-host> -U <user> -c "SELECT 1;"

[ ] 5. 앱 재배포 (연결 정보 갱신 시)
        argocd app sync <app-name>

[ ] 6. 데이터 손실 범위 확인 및 기록
```

> 상세 절차: [runbooks/database-failover.md](../runbooks/database-failover.md)

---

### S5: SCP 리전 전체 장애 (kr-west1)

**예상 복구 시간**: 4~8시간 (kr-east1 DR 사이트 전환)

> **전제조건**: kr-east1에 DR 인프라가 사전 프로비저닝된 상태

```
[ ] 1. SCP 장애 현황 확인
        - SCP 상태 페이지 접속
        - kr-west1 리전 장애 공식 확인

[ ] 2. 에스컬레이션 3단계 이상 가동 (§2 참조)

[ ] 3. DR 전환 결정 승인 (부서장 이상)

[ ] 4. kr-east1 인프라 상태 확인
        export TF_VAR_region=kr-east1
        tofu plan -var-file=prod-dr.tfvars -parallelism=3

[ ] 5. DNS 전환 (필요 시)
        # SCP DNS 또는 외부 DNS 레코드를 kr-east1 LB IP로 변경

[ ] 6. kr-east1 클러스터에 ArgoCD 재설치 (S2-B 절차)

[ ] 7. Vault 복원 (S1-B 절차, kr-east1 클러스터 대상)

[ ] 8. 모든 앱 동기화 확인

[ ] 9. 서비스 정상화 확인 후 사용자 공지

[ ] 10. kr-west1 복구 후 역전환 계획 수립
         - 데이터 동기화 방향 확인
         - 순차적 역전환 (트래픽 분산 → 전환 → 정리)
```

---

### S6: GitLab 저장소 접근 불가

**예상 복구 시간**: 1시간

```
[ ] 1. GitLab 접근 불가 여부 확인
        curl -I https://git.example.com/health

[ ] 2. ArgoCD 저장소 상태 확인
        argocd repo list

[ ] 3. GITLAB_TOKEN 만료 여부 확인
        # 토큰 만료 시 갱신 후 Secret 업데이트
        kubectl create secret generic argocd-gitlab-token \
          --from-literal=token=<new-token> \
          -n argocd --dry-run=client -o yaml | kubectl apply -f -

[ ] 4. GitLab 복구 대기 중 대응
        - ArgoCD selfHeal/autoSync 임시 비활성화 (불필요한 재시도 방지)
          argocd app set <app> --sync-policy none

        - 긴급 변경 필요 시 kubectl 직접 적용 (임시 방편)
          kubectl apply -f app-manifests/overlays/<env>/

[ ] 5. GitLab 복구 후
        - ArgoCD 저장소 재연결 확인
        - autoSync 재활성화
          argocd app set <app> --sync-policy automated
        - 동기화 상태 확인
          argocd app sync app-of-apps --cascade
```

---

### S7: 보안 침해 (Secrets 노출)

**예상 복구 시간**: 2~4시간 (즉각 대응 필수)

> **우선순위**: 서비스 복구보다 피해 확산 방지가 우선입니다.

```
[ ] 1. 즉각 접근 차단
        - 노출된 토큰/키 즉시 폐기 (SCP 콘솔 → IAM → 키 삭제)
        - 영향받은 서비스 계정 비활성화

[ ] 2. 에스컬레이션 즉시 가동 (심각도에 따라 2~3단계)

[ ] 3. 피해 범위 조사
        - 감사 로그 확인 (SCP 콘솔 → CloudTrail)
        - 비인가 리소스 생성 여부 확인
        kubectl get all -A | grep -v "Running\|Completed"

[ ] 4. 모든 시크릿 로테이션
        # Vault의 모든 시크릿 순환
        /usr/bin/make rotate-secrets ENV=prod

        # SCP Access Key 재발급
        # SCP 콘솔 → IAM → 서비스 계정 → 키 재발급
        # 재발급 후 ~/.claude/settings.json 업데이트

[ ] 5. GitLab Personal Access Token 재발급
        # GitLab → Settings → Access Tokens → 기존 토큰 폐기 후 재발급
        kubectl create secret generic argocd-gitlab-token \
          --from-literal=token=<new-token> \
          -n argocd --dry-run=client -o yaml | kubectl apply -f -

[ ] 6. Kyverno/OPA 정책 위반 여부 재검증
        /usr/bin/make policy-test

[ ] 7. 보안 감사 보고서 작성
        - 노출 경위, 영향 범위, 조치 내용 문서화

[ ] 8. 재발 방지 조치
        - Secret 파일 `.gitignore` 확인
        - pre-commit hook에 secret 스캔 추가
        - `make security-scan` CI 강화
```

---

## 4. 복구 후 공통 검증 절차

모든 시나리오 복구 완료 후 아래 체크리스트를 순서대로 수행합니다.

```
[ ] 1. 인프라 상태 검증
        /usr/bin/make health-check ENV=<env>
        tofu plan -var-file=<env>.tfvars -parallelism=3
        # → "No changes." 확인

[ ] 2. 클러스터 컴포넌트 정상 확인
        kubectl get nodes                          # 모든 노드 Ready
        kubectl get pods -A | grep -v Running | grep -v Completed
        # → 비정상 Pod 없음 확인

[ ] 3. ArgoCD 앱 전체 동기화 확인
        argocd app list | grep -E "OutOfSync|Degraded|Unknown"
        # → 없음 확인

[ ] 4. Vault 상태 확인
        kubectl exec -n vault openbao-0 -- vault status
        # → Sealed: false, Initialized: true

[ ] 5. 주요 서비스 엔드포인트 접근 확인
        # ArgoCD UI
        kubectl port-forward svc/argocd-server -n argocd 8080:443
        curl -k https://localhost:8080/healthz

        # SigNoz 메트릭 수신 확인
        kubectl get pods -n monitoring

[ ] 6. 인증서 만료일 확인
        kubectl get certificate -A -o json | \
          jq '.items[] | {name: .metadata.name, expiry: .status.notAfter}'

[ ] 7. 외부 시크릿 동기화 확인
        kubectl get externalsecret -A
        # → 모든 항목 Ready: True

[ ] 8. 감사 로그 기록
        - 장애 시작 시각
        - 감지 시각
        - 복구 완료 시각
        - 적용한 체크리스트 항목
        - 후속 조치 사항

[ ] 9. 모니터링 알림 재활성화 확인
        kubectl get alertmanagerconfig -A
```

---

## 5. 백업 현황 및 복구 지점

| 구성요소 | 백업 방식 | 주기 | 보관 위치 | 보관 기간 |
|----------|----------|------|-----------|-----------|
| Vault 스냅샷 | `make backup-vault` | 주 1회 (주간 작업) | SCP Object Storage `scp-bucket/vault-backups/` | 90일 |
| Terraform State | S3 백엔드 (자동) | 변경 시마다 | SCP Object Storage `<env>-tfstate/` | 버전 관리 |
| K8s 리소스 매니페스트 | Git (GitLab) | 커밋 시마다 | `git.example.com/scp-gitops/` | 영구 |
| DBaaS 데이터 | SCP DBaaS 자동 백업 | 일 1회 | SCP 관리 | 7일 |
| DBaaS 아카이브 | SCP DBaaS 아카이브 | 매 1440분 | SCP 관리 | 설정값 |

**Vault 백업 수동 실행**
```bash
/usr/bin/make backup-vault ENV=prod
# → SCP Object Storage에 자동 업로드
```

**Terraform State 특정 시점 복원**
```bash
# S3 버전 목록 확인
aws s3api list-object-versions \
  --bucket <tfstate-bucket> \
  --prefix <env>/terraform.tfstate \
  --endpoint-url https://service.example-cloud.com

# 특정 버전 복원
aws s3api get-object \
  --bucket <tfstate-bucket> \
  --key <env>/terraform.tfstate \
  --version-id <version-id> \
  terraform.tfstate.restore
```

---

## 관련 문서

| 문서 | 내용 |
|------|------|
| [troubleshooting-guide.md](troubleshooting-guide.md) | 오류별 상세 트러블슈팅 |
| [runbooks/vault-unseal.md](../runbooks/vault-unseal.md) | Vault 봉인 해제 상세 절차 |
| [runbooks/argocd-disaster-recovery.md](../runbooks/argocd-disaster-recovery.md) | ArgoCD 재해 복구 상세 절차 |
| [runbooks/cluster-recovery.md](../runbooks/cluster-recovery.md) | 클러스터 복구 상세 절차 |
| [runbooks/database-failover.md](../runbooks/database-failover.md) | 데이터베이스 장애 전환 절차 |
| [operator-guide.md](../operator-guide.md) | Day-2 운영 절차 전반 |
