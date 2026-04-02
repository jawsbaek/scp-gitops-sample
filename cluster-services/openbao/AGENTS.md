<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# openbao

## Purpose

HashiCorp Vault 호환 오픈소스 시크릿 관리 솔루션인 OpenBao를 HA로 배포합니다.
Raft 통합 스토리지 기반 3노드 클러스터로 운영되며 SCP KMS로 자동 언실합니다.
Kubernetes 워크로드 인증, 애플리케이션 시크릿, 플랫폼 서비스 자격증명을 관리합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `argocd-application.yaml` | Argo CD Application 정의 |
| `helm-values.yaml` | HA 공통 Helm Values (3 replicas, Raft, Auto-Unseal) |
| `helm-values-dev.yaml` | dev 오버라이드 (리소스 최소화) |
| `helm-values-prod.yaml` | prod 오버라이드 (보강된 리소스) |
| `vault-auth-k8s.yaml` | Kubernetes Auth Method 설정 |
| `vault-policy-*.hcl` | 환경별 정책 (app, platform, external-secrets) |
| `README.md` | 초기화, 헬스체크, 트러블슈팅 |

## For AI Agents

### Working In This Directory

1. **Helm Values 조정**: `helm-values.yaml`에서:
   - 이미지 버전 업데이트
   - 레플리카 수 변경 (HA 구성)
   - PVC 크기 조정
   - KMS 자동 언실 설정

2. **정책 추가**: 새로운 `vault-policy-*.hcl` 파일 생성:
   ```hcl
   path "secret/data/my-app/*" {
     capabilities = ["read", "list"]
   }
   ```

3. **초기화 (최초 1회만)**:
   ```bash
   kubectl exec -n openbao openbao-0 -- bao operator init
   # Recovery Key와 Root Token을 안전하게 보관
   ```

### Common Patterns

**네임스페이스별 권한 분리**:
- `vault-policy-app-dev.hcl` — dev 앱 (secret/data/dev/* 읽기)
- `vault-policy-app-staging.hcl` — staging 앱
- `vault-policy-app-prod.hcl` — prod 앱
- `vault-policy-external-secrets.hcl` — ESO (모든 경로 읽기)
- `vault-policy-platform.hcl` — 플랫폼 서비스 (읽기/쓰기)

**Agent Injector 사용**:
```yaml
podAnnotations:
  vault.hashicorp.com/agent-inject: "true"
  vault.hashicorp.com/agent-inject-secret-app-config: "secret/data/my-app/config"
```

## Dependencies

### Internal

- **cert-manager**: Vault TLS 인증서 (`vault-server-tls`)
- **secrets**: External Secrets Operator가 Vault에서 시크릿 동기화
- **network-policies**: OpenBao API 접근 제어 (8200 포트)

### External

- **SCP KMS**: 자동 언실 (Auto-Unseal)
- **SCP Block Storage**: Raft 데이터 및 감사 로그 PVC

## Service Integration Points

**Kubernetes Auth Method**:
- Pod SA가 OpenBao에 인증하여 토큰 획득
- 정책 기반 권한 제어

**External Secrets Operator**:
- ClusterSecretStore가 OpenBao 연결
- ExternalSecret으로 Kubernetes Secret 자동 동기화

## Common Issues & Solutions

**Unseal 실패**
- SCP KMS 접근 권한 확인
- `kubectl logs -n openbao openbao-0` 로 오류 확인

**초기화 상태 확인**
```bash
kubectl exec -n openbao openbao-0 -- bao status
# Initialized: true, Sealed: false, Active: true 확인
```

**Raft 클러스터 상태 검증**
```bash
kubectl exec -n openbao openbao-0 -- bao operator raft list-peers
# 3개 노드 모두 alive 상태 확인
```

**시크릿 동기화 실패**
- ClusterSecretStore 연결 확인: `kubectl describe clustersecretstore openbao-cluster`
- Vault 정책 권한 검증: `vault policy read external-secrets`
