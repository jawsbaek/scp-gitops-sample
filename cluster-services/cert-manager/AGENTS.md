<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# cert-manager

## Purpose

Kubernetes 클러스터 내 TLS 인증서를 자동으로 발급, 갱신, 관리합니다.
SCP GitOps 환경에서는 자체 서명(Self-signed) CA를 부트스트랩하여 내부 서비스(ArgoCD, OpenBao)에 TLS 인증서를 제공합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `namespace.yaml` | cert-manager 네임스페이스 정의 |
| `cluster-issuer-selfsigned.yaml` | Self-signed 루트 CA → 내부 CA → ClusterIssuer 부트스트랩 |
| `certificates/argocd-tls.yaml` | ArgoCD 서버 TLS 인증서 (90일, 15일 전 갱신) |
| `certificates/vault-tls.yaml` | OpenBao(Vault) 서버 TLS 인증서 |
| `kustomization.yaml` | 전체 리소스 묶음 |

## For AI Agents

### Working In This Directory

1. **새 인증서 추가**: `certificates/` 디렉토리에 새 Certificate 리소스 생성:
   ```yaml
   apiVersion: cert-manager.io/v1
   kind: Certificate
   metadata:
     name: my-service-tls
     namespace: my-namespace
   spec:
     secretName: my-service-tls-secret
     duration: 2160h  # 90 days
     renewBefore: 360h  # 15 days
     dnsNames:
       - my-service.example.internal
     issuerRef:
       name: scp-ca-issuer
       kind: ClusterIssuer
   ```

2. **부트스트랩 순서 검증**: 반드시 다음 순서로 적용:
   - selfsigned-issuer ClusterIssuer
   - scp-ca Certificate (isCA: true)
   - scp-ca-issuer ClusterIssuer

### Common Patterns

**인증서 갱신 주기**:
- 유효기간: 90일
- 자동 갱신: 15일 전

**ClusterIssuer 구성**:
- 모든 네임스페이스에서 사용 가능
- Self-signed 루트 → 내부 CA로 계층화

## Dependencies

### Internal

- **namespaces**: cert-manager 네임스페이스 필수
- **argocd**, **openbao**, **service-mesh**: 발급된 인증서 사용

### External

- 없음 (내부 자체 서명 CA)

## Service Integration Points

**발급된 인증서 사용처**:
- ArgoCD: HTTPS 서버 인증서
- OpenBao: HA mTLS 클러스터 인증서
- Istio Ingress Gateway: 메인 TLS 인증서
- External Secrets Operator: Vault 신뢰 앵커

## Common Issues & Solutions

**인증서 발급 실패**
- `scp-ca-secret` 생성 여부 확인
- 부트스트랩 순서 검증: ClusterIssuer → Certificate(isCA) → ClusterIssuer
- `kubectl describe certificate {name} -n {ns}`로 상태 확인
- `kubectl describe certificaterequest -n {ns}`로 오류 확인

**인증서 갱신 지연**
- cert-manager 컨트롤러 로그 확인: `kubectl logs -n cert-manager`
- 네임스페이스 존재 여부 확인

**CA 갱신 시 연쇄 재발급**
- 정상 동작: CA 갱신 시 하위 인증서도 자동 재발급
- Pod 재시작 불필요 (마운트된 Secret 자동 리로드)
