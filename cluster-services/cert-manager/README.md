# cert-manager

## 목적 및 역할

cert-manager는 Kubernetes 클러스터 내 TLS 인증서를 자동으로 발급·갱신·관리하는 컴포넌트입니다.
SCP GitOps 환경에서는 외부 CA 없이 자체 서명(Self-signed) CA를 부트스트랩하여 내부 서비스(ArgoCD, OpenBao/Vault)에 TLS 인증서를 제공합니다.

```
selfsigned-issuer (ClusterIssuer)
  └─▶ scp-ca (Certificate, isCA=true)  →  scp-ca-secret
        └─▶ scp-ca-issuer (ClusterIssuer)
              ├─▶ argocd-server-tls  (argocd 네임스페이스)
              └─▶ vault-server-tls   (vault 네임스페이스)
```

## 파일 설명

| 파일 | 설명 |
|------|------|
| `namespace.yaml` | `cert-manager` 네임스페이스 정의 (실제 생성은 `namespaces/base/system-namespaces.yaml`에서 관리) |
| `cluster-issuer-selfsigned.yaml` | Self-signed 루트 Issuer → SCP 내부 CA 인증서(10년) → `scp-ca-issuer` ClusterIssuer 순서로 부트스트랩 |
| `certificates/argocd-tls.yaml` | ArgoCD 서버 TLS 인증서 (90일, 15일 전 자동 갱신, DNS: `argocd.example.com`) |
| `certificates/vault-tls.yaml` | OpenBao(Vault) 서버 TLS 인증서 (90일, 15일 전 자동 갱신) |
| `kustomization.yaml` | 위 리소스를 묶는 Kustomize 진입점 |

## 환경별 차이점

현재 모든 환경(dev/staging/prod)에서 동일한 Self-signed CA를 사용합니다.
추후 SCP 내부 PKI 연동 시 `cluster-issuer-selfsigned.yaml` 대신 `cluster-issuer-scp.yaml`로 교체 예정입니다.

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| Issuer 유형 | Self-signed | Self-signed | Self-signed (→ SCP PKI 전환 예정) |
| CA 유효기간 | 10년 | 10년 | 10년 |
| 인증서 갱신 주기 | 90일 (15일 전) | 90일 (15일 전) | 90일 (15일 전) |

## 연동 컴포넌트

- **ArgoCD** (`cluster-services/argocd/`): `argocd-server-tls` 인증서를 ArgoCD 서버 HTTPS에 사용
- **OpenBao/Vault** (`cluster-services/openbao/`): `vault-server-tls` 인증서를 Vault HA 클러스터 mTLS에 사용
- **Istio/service-mesh** (`cluster-services/service-mesh/`): `scp-ca-issuer`를 통해 서비스 메시 인증서 발급 가능
- **External Secrets Operator** (`cluster-services/secrets/`): Vault 연동 시 `vault-server-tls`의 `ca.crt`를 신뢰 앵커로 참조

## 헬스 체크 및 검증 명령어

```bash
# cert-manager Pod 상태 확인
kubectl get pods -n cert-manager

# ClusterIssuer 상태 확인 (READY=True 이어야 함)
kubectl get clusterissuer

# 발급된 인증서 목록 및 상태 확인
kubectl get certificate -A

# 인증서 상세 확인 (갱신 시각, 만료 시각)
kubectl describe certificate argocd-server-tls -n argocd
kubectl describe certificate vault-server-tls -n vault

# CertificateRequest 이벤트 확인 (발급 실패 시 원인 파악)
kubectl get certificaterequest -A
kubectl describe certificaterequest -n argocd

# Secret에 실제 인증서가 저장되었는지 확인
kubectl get secret argocd-server-tls -n argocd -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -noout -dates
kubectl get secret vault-server-tls -n vault -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -noout -dates
```

## 자주 발생하는 문제 해결

### 인증서 발급 실패 (Certificate Not Ready)

```bash
# 원인 확인
kubectl describe certificate <이름> -n <네임스페이스>
kubectl describe certificaterequest -n <네임스페이스>

# cert-manager 컨트롤러 로그 확인
kubectl logs -n cert-manager -l app=cert-manager --tail=50
```

**주요 원인:**
- `scp-ca-secret`이 아직 생성되지 않은 경우: `cluster-issuer-selfsigned.yaml` 적용 순서 확인 (selfsigned-issuer → scp-ca Certificate → scp-ca-issuer 순)
- 네임스페이스가 존재하지 않는 경우: `namespaces/` 컴포넌트를 먼저 적용

### CA 갱신 시 연쇄 인증서 재발급

CA 인증서(`scp-ca`)가 갱신되면 하위 인증서(`argocd-server-tls`, `vault-server-tls`)도 자동으로 재발급됩니다.
재발급 중에는 ArgoCD/Vault Pod가 인증서를 자동으로 리로드하므로 별도 재시작이 불필요합니다.

### ArgoCD TLS DNS 이름 변경

`certificates/argocd-tls.yaml`의 `dnsNames` 항목에 실제 접근 주소를 추가한 뒤 Kustomize를 재적용합니다.
