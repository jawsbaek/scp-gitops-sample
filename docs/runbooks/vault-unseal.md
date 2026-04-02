# 런북: Vault(OpenBao) Unseal 절차

---

| 항목 | 내용 |
|------|------|
| 마지막 검토일 | 2026-03-09 |
| 소요 시간 예상 | 10~20분 (수동 unseal) |
| 위험 수준 | 🔴 높음 — Vault Sealed 상태에서는 모든 Secret 접근 불가 |
| 담당 역할 | Security Engineer / Platform Engineer (Unseal 키 보유자 2인 이상 필요) |

---

## 사전 확인 체크리스트

절차 시작 전 아래 항목을 모두 확인하십시오.

- [ ] kubectl 컨텍스트가 올바른 클러스터를 가리키는지 확인
  ```bash
  kubectl config current-context
  ```
- [ ] vault Pod가 존재하고 Running 상태인지 확인 (Sealed ≠ CrashLoop)
  ```bash
  kubectl get pods -n vault
  ```
- [ ] Vault 현재 상태 확인
  ```bash
  kubectl exec -n vault openbao-0 -- vault status
  ```
- [ ] Unseal 키 3개를 안전한 저장소(예: 팀 내 비밀번호 관리자, 오프라인 저장매체)에서 조회 가능한지 확인
  - **절대 주의**: Unseal 키는 터미널 히스토리, 로그, 슬랙 등에 노출되어서는 안 됩니다
- [ ] ESO(External Secrets Operator)가 Vault Secret 접근 실패 중인지 확인
  ```bash
  kubectl get externalsecret -A | grep -v SecretSynced
  ```
- [ ] Vault Sealed 원인 파악 (정상 재시작 vs. 이상 종료)
  ```bash
  kubectl logs -n vault openbao-0 --previous 2>/dev/null | tail -30
  ```

---

## 재시작 후 Vault Sealed 상태

Vault Pod 재시작 시 자동으로 Sealed 상태가 됨.
현재 수동 unseal 방식 사용 (TODO: SCP KMS Auto Unseal 전환).

### Sealed 상태 영향 범위

Vault가 Sealed 상태인 동안:
- 모든 ESO SecretStore가 동기화 실패
- 새로운 DB 자격증명 발급 불가
- ArgoCD가 Vault 의존 Secret을 갱신하지 못함

```bash
# Sealed로 인한 영향받는 ExternalSecret 목록
kubectl get externalsecret -A -o jsonpath=\
'{range .items[*]}{.metadata.namespace}/{.metadata.name}: {.status.conditions[0].message}{"\n"}{end}' \
| grep -i "vault\|error\|failed"
```

---

## Unseal 절차

```bash
# Vault 상태 확인
kubectl exec -n vault openbao-0 -- vault status

# Sealed: true 인 경우 unseal 실행 (3개 키 입력 필요)
# unseal key는 초기화 시 /tmp/vault-init-<env>.json에 저장됨
# 반드시 안전한 저장소에서 키를 가져올 것

kubectl exec -n vault openbao-0 -- vault operator unseal <key-1>
kubectl exec -n vault openbao-0 -- vault operator unseal <key-2>
kubectl exec -n vault openbao-0 -- vault operator unseal <key-3>

# Sealed: false 확인
kubectl exec -n vault openbao-0 -- vault status
```

### HA 구성 시 복수 Pod Unseal

StatefulSet으로 Vault를 3 replica로 운영하는 경우, 각 Pod를 개별 unseal해야 합니다.

```bash
# 각 Pod 상태 확인
for i in 0 1 2; do
  echo "=== openbao-$i ==="
  kubectl exec -n vault openbao-$i -- vault status 2>/dev/null | grep -E "Sealed|HA Status|Active Node"
done

# Sealed Pod 순서대로 unseal (Active 노드를 마지막으로)
for i in 1 2 0; do
  SEALED=$(kubectl exec -n vault openbao-$i -- vault status 2>/dev/null | grep "^Sealed" | awk '{print $2}')
  if [ "$SEALED" = "true" ]; then
    echo "=== openbao-$i unseal 시작 ==="
    kubectl exec -n vault openbao-$i -- vault operator unseal <key-1>
    kubectl exec -n vault openbao-$i -- vault operator unseal <key-2>
    kubectl exec -n vault openbao-$i -- vault operator unseal <key-3>
  fi
done
```

### 롤백 절차

Unseal 후 이상 동작 감지 시 의도적으로 재봉인(Seal):

```bash
# Vault 재봉인 (Root Token 필요)
kubectl exec -n vault openbao-0 -- vault operator seal

# 로그 확인 후 원인 파악
kubectl logs -n vault openbao-0 --since=5m

# 문제 해결 후 재unseal 진행
```

### 완료 검증

```bash
# Vault 봉인 해제 확인
kubectl exec -n vault openbao-0 -- vault status | grep -E "Sealed|HA Status"

# ESO가 Vault에서 Secret을 정상 동기화하는지 확인
kubectl annotate secretstore vault-backend -n <namespace> \
  force-sync=$(date +%s) --overwrite 2>/dev/null || true
kubectl get secretstore -A

# ExternalSecret 동기화 재시도
kubectl get externalsecret -A | grep -v SecretSynced | head -10

# Vault 기본 API 경로 응답 확인 (인증 없이 health 체크 가능)
kubectl exec -n vault openbao-0 -- \
  vault read sys/health --format=json 2>/dev/null | jq '{sealed: .sealed, standby: .standby}'
```

---

## Auto Unseal 전환 (권장)

TODO: SCP KMS(Key Management Service) 연동으로 자동 unseal 구성.

```hcl
seal "transit" {
  address  = "https://service.example.internal"
  token    = "<kms-token>"
  key_name = "autounseal-key"
}
```

### Auto Unseal 전환 절차 (계획)

1. SCP KMS에서 `autounseal-key` 생성
2. OpenBao HCL 설정에 `seal "transit"` 블록 추가
3. `vault operator migrate` 명령으로 기존 암호화 키 마이그레이션
4. Pod 재시작 후 자동 unseal 동작 확인

---

## Vault 초기화 (신규 클러스터)

기존 초기화 이력이 없는 경우에만 실행:

```bash
# Vault 초기화 (Shamir 방식, 5키 3임계값)
kubectl exec -n vault openbao-0 -- \
  vault operator init -key-shares=5 -key-threshold=3 \
  -format=json > /tmp/vault-init-<env>.json

# 출력된 unseal key 및 root token을 즉시 안전한 저장소에 보관
# 이 파일은 절대 Git에 커밋하거나 공유 채널에 전송하지 않습니다
chmod 600 /tmp/vault-init-<env>.json

echo "초기화 완료. unseal key 및 root token을 팀 비밀번호 관리자에 저장하십시오."
```

---

## 비상 연락처

| 역할 | 연락처 |
|------|--------|
| SCP 지원팀 (KMS 관련) | support@samsungsds.com |
| Security팀 온콜 (Unseal 키 보유) | 내부 슬랙 `#security-oncall` |
| Vault 관리자 | 내부 슬랙 `#platform-vault` |
