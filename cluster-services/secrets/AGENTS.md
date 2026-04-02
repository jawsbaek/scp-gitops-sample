<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# secrets

## Purpose

External Secrets Operator(ESO)를 통해 OpenBao의 시크릿을 Kubernetes Secret으로 자동 동기화합니다.
Pod 재시작 없이 OpenBao의 시크릿 변경이 즉시 반영됩니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `cluster-secret-store.yaml` | ClusterSecretStore (OpenBao 연결 설정) |
| `external-secrets-config.yaml` | ExternalSecret 템플릿 및 정책 |
| `eso-helm-values.yaml` | External Secrets Operator Helm 설정 |
| `vault-values.yaml` | (레거시) Vault Provider 설정 |
| `external-secret-templates/` | ExternalSecret 샘플 (app-config.yaml, db-credentials.yaml) |
| `kustomization.yaml` | 리소스 묶음 |

## For AI Agents

### Working In This Directory

1. **새 시크릿 동기화 추가**: ExternalSecret 리소스 생성:
   ```yaml
   apiVersion: external-secrets.io/v1beta1
   kind: ExternalSecret
   metadata:
     name: my-app-secrets
     namespace: my-namespace
   spec:
     refreshInterval: 1h
     secretStoreRef:
       name: openbao-cluster
       kind: ClusterSecretStore
     target:
       name: my-app-secrets
       creationPolicy: Owner
     data:
       - secretKey: api-key
         remoteRef:
           key: scp/apps/{env}/my-app
           property: api_key
   ```

2. **시크릿 경로 규칙**: OpenBao에서 저장할 경로:
   - `scp/apps/dev/*` — dev 환경
   - `scp/apps/staging/*` — staging 환경
   - `scp/apps/prod/*` — prod 환경
   - `scp/platform/*` — 플랫폼 서비스

### Common Patterns

**ClusterSecretStore 설정**:
- OpenBao 엔드포인트: `https://openbao.vault.svc.cluster.local:8200`
- 인증: Kubernetes Auth Method
- 정책: `external-secrets` (ESO 전용 읽기 권한)

**자동 갱신**:
- refreshInterval: 1h (기본값)
- OpenBao의 시크릿 변경 시 자동 동기화

**Secret 템플릿**:
- `creationPolicy: Owner` — ESO가 Secret 소유
- `immutable: false` — Pod 재시작 없이 변경 반영

## Dependencies

### Internal

- **openbao**: ExternalSecret이 동기화하는 시크릿 저장소
- **cert-manager**: OpenBao TLS 인증서 신뢰

### External

- **OpenBao**: 시크릿 저장소
- **SCP IAM**: Kubernetes Auth Method로 인증

## Service Integration Points

**DB 자격증명**:
- CNPG 클러스터의 ExternalSecret
- App Deployment의 환경 변수

**플랫폼 서비스**:
- Harbor 로봇 토큰
- GitLab SSH 키
- 기타 통합 자격증명

## Common Issues & Solutions

**ExternalSecret 미동기**
```bash
kubectl get externalsecret -n {ns}
kubectl describe externalsecret {name} -n {ns}

# 오류 메시지 확인
kubectl get externalsecret {name} -n {ns} -o jsonpath='{.status.conditions[*].message}'
```

**ClusterSecretStore 연결 실패**
```bash
kubectl describe clustersecretstore openbao-cluster

# OpenBao 엔드포인트 접근 가능 여부 확인
kubectl run test --rm -it --image=curl -- \
  curl -k https://openbao.vault.svc.cluster.local:8200/v1/sys/health
```

**Vault 정책 권한 오류**
```bash
# ESO 정책 확인
vault policy read external-secrets

# OpenBao에 경로가 있는지 확인
vault kv get scp/apps/{env}/my-app
```

**Pod에서 Secret 마운트 안 됨**
```bash
# ExternalSecret 완료 여부 확인
kubectl get externalsecret {name} -n {ns} -o jsonpath='{.status.syncedResourceVersion}'

# Secret 실제 생성 여부 확인
kubectl get secret -n {ns}
```
