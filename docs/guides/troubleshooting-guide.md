# SCP GitOps 트러블슈팅 가이드

> **대상**: SCP GitOps 인프라를 운영하는 DevOps/SRE 엔지니어
> **환경**: SCP Provider v2 (`samsungcloudplatformv2` v3.1.7) + OpenTofu 1.8.8 + SKE

---

## 목차

1. [빠른 진단 플로우차트](#1-빠른-진단-플로우차트)
2. [SCP API 오류](#2-scp-api-오류)
3. [Terraform/OpenTofu 오류](#3-terraformopentofu-오류)
4. [Kubernetes 오류](#4-kubernetes-오류)
5. [ArgoCD 오류](#5-argocd-오류)
6. [Vault/OpenBao 오류](#6-vaultopenbao-오류)

---

## 1. 빠른 진단 플로우차트

```mermaid
flowchart TD
    A[문제 발생] --> B{어느 레이어?}

    B --> C[인프라 IaC]
    B --> D[Kubernetes]
    B --> E[GitOps/ArgoCD]
    B --> F[시크릿/Vault]

    C --> C1{tofu 오류 코드?}
    C1 -->|401/403| C2[SCP API 인증 오류 → §2.1/§2.2]
    C1 -->|429| C3[레이트 리밋 → §2.4]
    C1 -->|400| C4[잘못된 파라미터 → §2.3 / provisioning-issues.md FAQ]
    C1 -->|State Lock| C5[상태 잠금 → §3.1]
    C1 -->|Drift| C6[드리프트 감지 → §3.2]

    D --> D1{Pod 상태?}
    D1 -->|Pending| D2[스케줄링 실패 → §4.1]
    D1 -->|CrashLoopBackOff| D3[컨테이너 크래시 → §4.2]
    D1 -->|ImagePullBackOff| D4[이미지 풀 실패 → §4.3]
    D1 -->|PVC Pending| D5[PVC 바인딩 실패 → §4.4]

    E --> E1{ArgoCD 상태?}
    E1 -->|OutOfSync| E2[동기화 실패 → §5.1]
    E1 -->|Degraded| E3[헬스체크 실패 → §5.2]
    E1 -->|Unknown| E4[연결 끊김 → §5.3]

    F --> F1{Vault 상태?}
    F1 -->|Sealed| F2[봉인 해제 → §6.1]
    F1 -->|Token Error| F3[토큰 만료 → §6.2]
    F1 -->|ESO Sync Error| F4[ESO 동기화 실패 → §6.3]
```

---

## 2. SCP API 오류

### 2.1 401 Unauthorized — 인증 실패

**증상**
```
Error: request failed: status code 401, body: {"message":"Unauthorized"}
```

**원인 및 해결**

| 원인 | 확인 방법 | 해결 |
|------|-----------|------|
| `providers.tf`에 `account_id` 설정됨 | `grep account_id environments/providers.tf` | `account_id` 줄 주석 처리 (P-01 참조) |
| `SCP_TF_ACCESS_KEY` / `SCP_TF_SECRET_KEY` 미설정 | `echo $SCP_TF_ACCESS_KEY` | `~/.claude/settings.json` 또는 셸에 환경변수 등록 |
| `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` 미매핑 | S3 백엔드 초기화 실패 여부 확인 | Makefile 경유 실행 (`/usr/bin/make plan ENV=dev`) |

```hcl
# providers.tf — 올바른 설정
provider "samsungcloudplatformv2" {
  auth_url       = "https://iam.example-cloud.com/v1"
  default_region = var.region
  # account_id = var.account_id  ← HMAC 서명 실패 유발, 절대 활성화 금지
}
```

**재발 방지**: CI 파이프라인의 `terraform-validate.yaml`에서 `account_id` 설정 여부를 grep으로 자동 검사 추가.

---

### 2.2 403 Forbidden — 권한 부족

**증상**
```
Error: request failed: status code 403, body: {"message":"Forbidden"}
```

**원인 및 해결**

| 원인 | 해결 |
|------|------|
| IAM 정책에 해당 리소스 생성 권한 없음 | SCP 콘솔 → IAM → 서비스 계정 권한 확인 |
| 리소스가 다른 프로젝트 소속 | `var.project_id` 값 확인 — SCP 콘솔 프로젝트 ID와 일치 여부 검증 |
| 허용 리전 외 리소스 접근 시도 | `var.region` 이 `kr-west1` 또는 `kr-east1` 인지 확인 |

```bash
# 현재 설정된 환경변수 확인
echo "Access Key: ${SCP_TF_ACCESS_KEY:0:8}..."
echo "Region: $(grep default_region environments/providers.tf)"
```

**재발 방지**: `policies/conftest/terraform/region.rego`가 허용 리전 외 설정을 CI에서 차단.

---

### 2.3 400 Bad Request — 잘못된 파라미터

**증상**
```
Error: request failed: status code 400, body: {"message":"Invalid value for ..."}
```

**자주 틀리는 값 빠른 참조**

| 리소스 | 파라미터 | 잘못된 값 | 올바른 값 |
|--------|----------|-----------|-----------|
| VPC 서브넷 | `type` | `PUBLIC`, `PRIVATE` | `GENERAL` |
| IGW | `type` | `PUBLIC` | `IGW` |
| 보안 그룹 규칙 | `protocol` | `ALL` (대문자) | `null` 또는 `tcp`/`udp`/`icmp` (소문자) |
| IGW 방화벽 | `source`/`destination` | `0.0.0.0/0` | 구체적 CIDR |
| VM | `state` | (필드 누락) | `"ACTIVE"` 명시 필수 |
| VM boot_volume | `size` | `10`, `20` (8의 배수 아님) | `16`, `32`, `64` ... |
| 서브넷 이름 | 문자 수 | 21자 이상 | 최대 20자 |
| SG | `loggable` | `true` (로그 스토리지 미연결) | `false` |

상세 내용은 [provisioning-issues.md](../provisioning-issues.md)의 해당 이슈를 참조하세요.

---

### 2.4 429 Too Many Requests — 레이트 리밋

**증상**
```
Error: request failed: status code 429, body: {"message":"Too Many Requests"}
```

**원인**: SCP API는 동시 요청 수에 엄격한 제한이 있습니다. 기본 parallelism(10)으로 `tofu apply` 시 SG 규칙, IGW 방화벽 규칙 등 다수의 리소스를 병렬 생성할 때 발생합니다.

**즉각 해결**
```bash
# parallelism=3으로 재시도
tofu apply -parallelism=3 -var-file=dev.tfvars -auto-approve

# Makefile 경유 (parallelism=3 자동 적용)
/usr/bin/make apply ENV=dev
```

**IGW 방화벽 규칙 병렬 생성 시 추가 조치** (DEPLOYING 충돌)
```bash
# 방화벽 규칙만 별도로 parallelism=1 적용
tofu apply -parallelism=1 -target=module.environment.samsungcloudplatformv2_firewall_rule.rules \
  -var-file=dev.tfvars -auto-approve
```

**재발 방지**: Makefile에 `-parallelism=3`이 기본 설정되어 있습니다. 직접 `tofu` 명령 실행 시 반드시 옵션 추가.

---

### 2.5 404 Not Found — 리소스 미존재

**증상**
```
Error: request failed: status code 404
```

**원인 및 해결**

| 원인 | 해결 |
|------|------|
| SKE K8s 버전 미지원 | SCP 콘솔에서 지원 버전 확인 후 `k8s_version` 변경 (P-17, P-21 참조) |
| SG `loggable=true` — 로그 스토리지 미연결 | `loggable = false`로 변경 (P-07 참조) |
| state stale — SCP에서 이미 삭제된 리소스 | `tofu state rm <resource_address>` 후 재적용 |
| 키페어 콘솔 삭제 후 state 잔존 | `tofu state rm module.keypair.samsungcloudplatformv2_keypair.main` |

---

## 3. Terraform/OpenTofu 오류

### 3.1 상태 파일 잠금 (State Lock)

**증상**
```
Error: Error acquiring the state lock
Lock Info:
  ID:        xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
  Operation: OperationTypeApply
  Who:       user@hostname
```

**원인**: 이전 `tofu apply`가 비정상 종료되어 S3 백엔드의 DynamoDB 락이 해제되지 않은 상태.

**해결 절차**
```bash
# 1. 락 정보 확인 (Lock ID는 오류 메시지에서 확인)
tofu force-unlock <LOCK_ID> -force

# 2. 재실행
/usr/bin/make apply ENV=dev
```

> **주의**: `force-unlock`은 다른 사람이 실제로 작업 중일 때 실행하면 상태 파일이 손상될 수 있습니다. 팀원에게 먼저 확인하세요.

**재발 방지**: CI 파이프라인에서 `tofu apply` 완료 후 상태를 확인하고, 중단 시 알림 발송.

---

### 3.2 드리프트 감지 및 처리

**증상**
```bash
# tofu plan 결과에 예상치 못한 변경사항 표시
# 또는 drift-detect 워크플로우 알림
```

**드리프트 확인**
```bash
# 환경별 드리프트 감지 (평일 KST 09:00 자동 실행)
/usr/bin/make drift-detect ENV=dev

# 수동 실행
tofu plan -detailed-exitcode -var-file=dev.tfvars \
  -out=/tmp/drift-plan.tfplan
```

**드리프트 원인별 처리**

| 원인 | 처리 방법 |
|------|-----------|
| SCP 콘솔에서 직접 변경 | `tofu apply`로 Git 상태로 복원 |
| SCP 플랫폼 자동 변경 (유지보수 등) | `tofu import`로 state 업데이트 또는 코드 수정 후 apply |
| 리소스 SCP에서 삭제됨 | `tofu state rm` 후 재생성 |

**재발 방지**: 모든 변경은 반드시 Git → ArgoCD → tofu apply 경로를 통해서만 수행. SCP 콘솔 직접 변경 금지.

---

### 3.3 Provider 버전 충돌

**증상**
```
Error: Failed to query available provider packages
Could not retrieve the list of available versions for provider
```

**해결**
```bash
# lock 파일 재생성
cd environments
tofu providers lock -platform=linux_amd64 -platform=darwin_arm64

# 또는 캐시 초기화 후 재초기화
rm -rf .terraform .terraform.lock.hcl
tofu init
```

**현재 프로젝트 Provider 버전**
- `samsungcloudplatformv2`: `v3.1.7`
- OpenTofu: `1.8.8`

---

## 4. Kubernetes 오류

### 4.1 Pod Pending — 스케줄링 실패

**증상**: `kubectl get pods` 결과에서 `Pending` 상태가 지속됨.

**진단 절차**
```bash
# 1. 이벤트 확인
kubectl describe pod <pod-name> -n <namespace> | grep -A20 Events

# 2. 노드 리소스 확인
kubectl top nodes
kubectl describe nodes | grep -A5 "Allocated resources"

# 3. 네임스페이스 쿼터 확인
kubectl describe ns <namespace> | grep -A10 "Resource Quotas"

# 4. PodAffinity / Taint 확인
kubectl get nodes --show-labels
kubectl describe node <node> | grep Taints
```

**원인별 해결**

| 원인 | 해결 |
|------|------|
| 리소스 부족 (CPU/메모리) | SKE 노드 풀 스케일 업 또는 requests 값 조정 |
| 네임스페이스 ResourceQuota 초과 | `cluster-services/namespaces/`의 quota 값 상향 |
| PVC 미바인딩 | §4.4 PVC 트러블슈팅 참조 |
| Taint/Toleration 불일치 | Pod spec에 올바른 toleration 추가 |
| Kyverno 정책 위반으로 생성 거부 | `kubectl get policyreport -n <namespace>` 확인 |

---

### 4.2 CrashLoopBackOff — 컨테이너 반복 크래시

**진단 절차**
```bash
# 1. 로그 확인 (현재 + 이전 컨테이너)
kubectl logs <pod-name> -n <namespace>
kubectl logs <pod-name> -n <namespace> --previous

# 2. 상세 이벤트 확인
kubectl describe pod <pod-name> -n <namespace>

# 3. SecurityContext 위반 여부 확인 (readOnlyRootFilesystem 등)
kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.spec.containers[0].securityContext}'
```

**SCP 환경 특화 원인**

| 원인 | 증상 | 해결 |
|------|------|------|
| `readOnlyRootFilesystem: true`에서 임시 파일 쓰기 | `Read-only file system` 오류 | `emptyDir` 볼륨 마운트 추가 |
| `runAsNonRoot: true`인데 root 실행 앱 | `container has runAsNonRoot` 오류 | Dockerfile에서 `USER` 명령 추가 또는 `runAsUser` 지정 |
| Harbor에 이미지 없음 | `ImagePullBackOff` → §4.3 | 이미지를 Harbor에 미러링 |
| ESO 시크릿 미생성 | 환경변수 누락으로 앱 기동 실패 | §6.3 ESO 동기화 확인 |

---

### 4.3 ImagePullBackOff — 이미지 풀 실패

**진단 절차**
```bash
kubectl describe pod <pod-name> -n <namespace> | grep -A5 "Failed to pull image"
```

**SCP 환경 특화 원인 및 해결**

| 원인 | 해결 |
|------|------|
| `registry.example.com` 이외 레지스트리 사용 | 이미지 경로를 `registry.example.com/<project>/<image>:<tag>`로 수정 |
| `latest` 태그 사용 (Kyverno 정책 차단) | 구체적인 버전 태그 사용 (예: `1.0.0`) |
| Harbor 인증 정보 누락 | `imagePullSecrets` 설정 확인: `kubectl get secret -n <namespace> | grep harbor` |
| Harbor에 이미지 미존재 | Harbor 콘솔에서 이미지 푸시 또는 미러링 확인 |

```bash
# Harbor Pull Secret 생성 (누락 시)
kubectl create secret docker-registry harbor-pull-secret \
  --docker-server=registry.example.com \
  --docker-username=<robot-account> \
  --docker-password=<token> \
  -n <namespace>
```

---

### 4.4 PVC Pending — PVC 바인딩 실패

**진단 절차**
```bash
# 1. PVC 상태 확인
kubectl get pvc -A
kubectl describe pvc <pvc-name> -n <namespace>

# 2. StorageClass 확인
kubectl get storageclass
# driver가 blockstorage.csi.samsungcloud.com 인지 확인

# 3. VolumeSnapshotClass 확인
kubectl get volumesnapshotclass
```

**원인별 해결**

| 원인 | 해결 |
|------|------|
| StorageClass 미존재 | `cluster-services/storage/` kustomize 적용 확인 |
| CSI 드라이버 미설치 | SKE 콘솔에서 CSI 애드온 활성화 여부 확인 |
| 용량 쿼터 초과 | 네임스페이스 ResourceQuota의 `requests.storage` 값 상향 |
| `ReadWriteMany` 요청인데 블록 스토리지 | SCP 블록 스토리지는 `ReadWriteOnce`만 지원 — NFS 기반 StorageClass 사용 |

```bash
# PVC 볼륨 확장 (bs-sc 계열 지원)
kubectl patch pvc <pvc-name> -n <namespace> \
  -p '{"spec":{"resources":{"requests":{"storage":"50Gi"}}}}'
```

---

## 5. ArgoCD 오류

### 5.1 OutOfSync — 동기화 실패

**진단 절차**
```bash
# 1. 앱 상태 및 차이 확인
argocd app get <app-name>
argocd app diff <app-name>

# 2. 동기화 오류 메시지 확인
argocd app get <app-name> --output json | jq '.status.conditions'

# 3. ArgoCD 컨트롤러 로그
kubectl logs -n argocd deploy/argocd-application-controller --tail=100
```

**원인별 해결**

| 원인 | 해결 |
|------|------|
| GitLab 접근 불가 | `argocd repo list`로 저장소 연결 상태 확인 → `GITLAB_TOKEN` 갱신 |
| Kustomize 렌더링 오류 | 로컬에서 `kustomize build app-manifests/overlays/dev` 실행하여 오류 확인 |
| 외부 Helm 차트 참조 (정책 위반) | `gitops-control-plane/` 내 소스를 `git.example.com`로 변경 |
| selfHeal 루프 (Kyverno mutation 충돌) | Kyverno `mutate` 정책과 ArgoCD ignoreDifferences 설정 조율 |

```bash
# 강제 동기화 (주의: prod 환경에서는 신중하게)
argocd app sync <app-name> --force

# 모든 앱 일괄 동기화
argocd app sync app-of-apps --cascade
```

**재발 방지**: `selfHeal: true` 설정 시 Kyverno mutation webhook이 추가하는 필드를 `ignoreDifferences`에 등록.

---

### 5.2 Degraded — 헬스체크 실패

**증상**: ArgoCD UI에서 앱이 `Degraded` 상태.

**진단 절차**
```bash
# 1. 앱 내 리소스 상태 확인
argocd app get <app-name> --output tree

# 2. 문제 리소스 직접 확인
kubectl get all -n <namespace>
kubectl describe <resource-type> <resource-name> -n <namespace>

# 3. ArgoCD 헬스 커스텀 설정 확인
kubectl get cm argocd-cm -n argocd -o yaml | grep -A20 resource.customizations
```

**원인별 해결**

| 원인 | 해결 |
|------|------|
| Deployment rollout 진행 중 | `kubectl rollout status deploy/<name> -n <namespace>` 대기 |
| Pod CrashLoopBackOff | §4.2 참조 |
| StatefulSet PVC 바인딩 실패 | §4.4 참조 |
| Canary 배포 실패 (Argo Rollouts) | `kubectl argo rollouts get rollout <name> -n <namespace>` |

```bash
# Argo Rollouts 카나리 롤백
kubectl argo rollouts abort <rollout-name> -n <namespace>
kubectl argo rollouts undo <rollout-name> -n <namespace>
```

---

### 5.3 ArgoCD 자체 장애

**ArgoCD API Server 응답 없음**
```bash
# 재시작
kubectl rollout restart deploy/argocd-server -n argocd
kubectl rollout restart deploy/argocd-application-controller -n argocd
kubectl rollout restart deploy/argocd-repo-server -n argocd

# 상태 확인
kubectl get pods -n argocd
```

**ArgoCD 완전 재설치가 필요한 경우** → [runbooks/argocd-disaster-recovery.md](../runbooks/argocd-disaster-recovery.md) 참조

---

## 6. Vault/OpenBao 오류

### 6.1 Vault Sealed — 봉인 상태

**증상**
```bash
kubectl exec -n vault openbao-0 -- vault status
# Sealed: true
```

**즉각 해결** (Unseal Key 필요)
```bash
# unseal key 3개 순차 입력
kubectl exec -n vault openbao-0 -- vault operator unseal <unseal-key-1>
kubectl exec -n vault openbao-0 -- vault operator unseal <unseal-key-2>
kubectl exec -n vault openbao-0 -- vault operator unseal <unseal-key-3>

# 상태 재확인
kubectl exec -n vault openbao-0 -- vault status
# Sealed: false 확인
```

> **중요**: Unseal Key와 Root Token은 최초 `make vault-init` 시 생성된 `/tmp/vault-init-<ENV>.json`에 있습니다. 이 파일은 즉시 안전한 오프라인 장소에 백업해야 합니다.

**Vault 자동 봉인 해제 설정** → [runbooks/vault-unseal.md](../runbooks/vault-unseal.md) 상세 절차 참조

**재발 방지**: SCP Object Storage에 암호화된 Unseal Key 백업 + Vault Auto-unseal 구성 (Transit Secret Engine).

---

### 6.2 Token 만료 / 권한 오류

**증상**
```
permission denied
Code: 403. Errors: 1 error occurred: * permission denied
```

**진단 및 해결**
```bash
# 1. 현재 토큰 상태 확인
kubectl exec -n vault openbao-0 -- vault token lookup

# 2. ESO용 Vault 토큰 갱신
# ESO ClusterSecretStore에 설정된 Secret 확인
kubectl get secret vault-token -n external-secrets -o jsonpath='{.data.token}' | base64 -d

# 3. 신규 토큰 발급
kubectl exec -n vault openbao-0 -- vault token create \
  -policy=eso-policy \
  -ttl=8760h \
  -renewable=true

# 4. Secret 업데이트
kubectl create secret generic vault-token \
  --from-literal=token=<new-token> \
  -n external-secrets --dry-run=client -o yaml | kubectl apply -f -
```

**재발 방지**: `make rotate-secrets ENV=<env>`로 주기적 토큰 갱신. TTL이 긴 토큰(`8760h = 1년`) 또는 Vault의 Kubernetes Auth Method 사용.

---

### 6.3 ESO 동기화 실패

**증상**: Pod 기동 실패 또는 Secret이 생성되지 않음.

**진단 절차**
```bash
# 1. ExternalSecret 상태 확인
kubectl get externalsecret -A
kubectl describe externalsecret <name> -n <namespace>

# 2. ClusterSecretStore 연결 상태 확인
kubectl get clustersecretstore -A
kubectl describe clustersecretstore vault-backend

# 3. ESO 컨트롤러 로그
kubectl logs -n external-secrets deploy/external-secrets --tail=100

# 4. Vault 경로 존재 여부 직접 확인
kubectl exec -n vault openbao-0 -- vault kv get scp/apps/dev/database
```

**원인별 해결**

| 원인 | 해결 |
|------|------|
| Vault 봉인 상태 | §6.1 참조 |
| Vault 토큰 만료 | §6.2 참조 |
| Vault 경로 미존재 | `vault kv put <path> <key>=<value>` 로 시크릿 등록 |
| ESO CRD 미설치 | `kubectl get crd | grep externalsecrets.io` 확인 후 재설치 |
| refreshInterval 내 캐시 | `kubectl annotate externalsecret <name> -n <ns> force-sync=$(date +%s)` |

---

## 참고 문서

| 문서 | 내용 |
|------|------|
| [provisioning-issues.md](../provisioning-issues.md) | SCP API 400/4xx 이슈 48개 상세 기록 |
| [operator-guide.md](../operator-guide.md) | Day-0 ~ Day-2 운영 절차 전체 |
| [runbooks/vault-unseal.md](../runbooks/vault-unseal.md) | Vault 봉인 해제 상세 런북 |
| [runbooks/argocd-disaster-recovery.md](../runbooks/argocd-disaster-recovery.md) | ArgoCD 장애 복구 런북 |
| [runbooks/cluster-recovery.md](../runbooks/cluster-recovery.md) | 클러스터 노드 장애 복구 런북 |
| [runbooks/database-failover.md](../runbooks/database-failover.md) | DB 장애 전환 런북 |
