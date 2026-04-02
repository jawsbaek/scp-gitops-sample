# OpenBao — 시크릿 관리

HashiCorp Vault 호환 오픈소스 시크릿 관리 솔루션인 OpenBao를 SCP 환경에 HA로 배포합니다.
Raft 통합 스토리지 기반 3노드 클러스터로 운영되며 SCP KMS를 통해 자동 언실(Auto-Unseal)합니다.

## 아키텍처

```mermaid
graph TD
    subgraph "kr-west1 (Primary)"
        subgraph "openbao 네임스페이스"
            B1["openbao-0<br/>Active"]
            B2["openbao-1<br/>Standby"]
            B3["openbao-2<br/>Standby"]
            B1 -- Raft --> B2
            B1 -- Raft --> B3
        end
        KMS["SCP KMS<br/>자동 언실"] --> B1
    end
    subgraph "kr-east1 (DR — 추후 활성화)"
        DR["OpenBao DR<br/>Standby"]
    end
    B1 -- 스냅샷 복제 --> DR
    ESO["External Secrets Operator"] --> B1
    INJ["Agent Injector<br/>(사이드카 주입)"] --> B1
    APP["워크로드 파드"] --> INJ
```

## 디렉토리 구조

```
openbao/
├── argocd-application.yaml         # Argo CD Application 정의
├── helm-values.yaml                # HA 공통 Helm values
├── helm-values-dev.yaml            # dev 환경 오버라이드
├── helm-values-prod.yaml           # prod 환경 오버라이드
├── vault-auth-k8s.yaml             # Kubernetes Auth Method 설정
├── vault-policy-app-dev.hcl        # dev 앱 Vault 정책
├── vault-policy-app-staging.hcl    # staging 앱 Vault 정책
├── vault-policy-app-prod.hcl       # prod 앱 Vault 정책
├── vault-policy-external-secrets.hcl  # ESO용 Vault 정책
└── vault-policy-platform.hcl       # 플랫폼 서비스용 Vault 정책
```

## 주요 설정 (helm-values.yaml)

### 클러스터 구성

| 항목 | 값 | 설명 |
|------|-----|------|
| 이미지 | `registry.example.com/openbao/openbao:2.2.0` | SCP 내부 레지스트리 |
| HA replicas | 3 | Raft 3노드 |
| 스토리지 | Raft 통합 스토리지 | 외부 etcd/Consul 불필요 |
| 데이터 PVC | 50Gi (`scp-block-storage-retain`) | Raft 데이터 영구 보존 |
| 감사 로그 PVC | 10Gi (`scp-block-storage-retain`) | 감사 로그 영구 보존 |
| Auto-Unseal | SCP KMS (`kr-west1`) | 재시작 시 자동 복구 |
| TLS | cert-manager 발급 인증서 | 종단간 암호화 |

### Agent Injector

파드에 `vault.hashicorp.com/agent-inject: "true"` 어노테이션 추가 시 사이드카 자동 주입.
`openbao-injection: enabled` 레이블이 있는 네임스페이스에만 적용.

### 보안 컨텍스트

모든 컨테이너에 SCP 보안 정책 적용:
- `runAsNonRoot: true` (UID 100)
- `readOnlyRootFilesystem: true`
- `allowPrivilegeEscalation: false`
- `capabilities.drop: [ALL]`

## Vault 정책 구조

| 정책 파일 | 대상 | 권한 범위 |
|---------|------|---------|
| `vault-policy-app-dev.hcl` | dev 환경 앱 | `secret/data/dev/*` 읽기 |
| `vault-policy-app-staging.hcl` | staging 환경 앱 | `secret/data/staging/*` 읽기 |
| `vault-policy-app-prod.hcl` | prod 환경 앱 | `secret/data/prod/*` 읽기 |
| `vault-policy-external-secrets.hcl` | ESO | `secret/data/*` 읽기 |
| `vault-policy-platform.hcl` | 플랫폼 서비스 | `secret/data/platform/*` 읽기/쓰기 |

## 초기화 절차

OpenBao는 최초 설치 후 초기화와 Unseal 과정이 필요합니다.
SCP KMS Auto-Unseal 설정이 되어 있으면 Unseal은 자동으로 처리됩니다.

```bash
# 1. 파드 실행 확인
kubectl get pods -n openbao

# 2. OpenBao 초기화 (최초 1회)
kubectl exec -n openbao openbao-0 -- \
  bao operator init \
  -recovery-shares=5 \
  -recovery-threshold=3

# 초기화 결과로 출력되는 Recovery Key와 Root Token을 안전하게 보관

# 3. 초기화 상태 확인
kubectl exec -n openbao openbao-0 -- bao status

# 4. Kubernetes Auth Method 활성화
bao auth enable kubernetes
kubectl apply -f cluster-services/openbao/vault-auth-k8s.yaml

# 5. 정책 적용
bao policy write app-dev cluster-services/openbao/vault-policy-app-dev.hcl
bao policy write external-secrets cluster-services/openbao/vault-policy-external-secrets.hcl

# 6. 감사 로그 활성화
bao audit enable file file_path=/bao/audit/audit.log
```

## 헬스 체크

```bash
# OpenBao 상태 확인 (Initialized/Sealed/Active 여부)
kubectl exec -n openbao openbao-0 -- bao status

# Raft 클러스터 멤버 확인
kubectl exec -n openbao openbao-0 -- bao operator raft list-peers

# Readiness Probe 엔드포인트 직접 확인
kubectl exec -n openbao openbao-0 -- \
  curl -sk https://localhost:8200/v1/sys/health?standbyok=true | jq .

# Prometheus 메트릭 확인
kubectl exec -n openbao openbao-0 -- \
  curl -sk -H "X-Vault-Token: $ROOT_TOKEN" \
  https://localhost:8200/v1/sys/metrics?format=prometheus | head -30

# 파드 로그 확인
kubectl logs -n openbao openbao-0 --tail=50
```

## External Secrets Operator 연동

OpenBao에서 Kubernetes Secret으로 자동 동기화하려면 `cluster-services/secrets/` 디렉토리를 참고하세요.

```bash
# ClusterSecretStore 상태 확인
kubectl get clustersecretstore

# ExternalSecret 동기화 상태 확인
kubectl get externalsecret -A

# 특정 ExternalSecret 재동기화 강제 실행
kubectl annotate externalsecret <name> -n <namespace> \
  force-sync=$(date +%s) --overwrite
```

## 관련 파일

- `cluster-services/secrets/` — External Secrets Operator 설정
- `cluster-services/secrets/cluster-secret-store.yaml` — OpenBao 연결 설정
- `cluster-services/cert-manager/certificates/vault-tls.yaml` — OpenBao TLS 인증서
- `cluster-services/network-policies/allow-vault.yaml` — OpenBao NetworkPolicy
