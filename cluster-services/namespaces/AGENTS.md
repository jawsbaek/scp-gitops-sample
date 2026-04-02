<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# namespaces

## Purpose

클러스터 네임스페이스 및 레이블을 선언적으로 관리합니다.
시스템 네임스페이스(argocd, cert-manager, cnpg-system 등)와 애플리케이션 네임스페이스(dev-apps, staging-apps, prod-apps 등)를 정의합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `base/system-namespaces.yaml` | 시스템 네임스페이스 (argocd, kube-system 확장 등) |
| `base/app-namespaces.yaml` | 애플리케이션 네임스페이스 (dev-apps, staging-apps, prod-apps) |
| `overlays/{dev,staging,prod}/kustomization.yaml` | 환경별 오버레이 |
| `kustomization.yaml` | 전체 리소스 묶음 |

## For AI Agents

### Working In This Directory

1. **새 네임스페이스 추가**: `base/system-namespaces.yaml` 또는 `base/app-namespaces.yaml`에:
   ```yaml
   apiVersion: v1
   kind: Namespace
   metadata:
     name: my-namespace
     labels:
       managed-by: scp-gitops
       environment: dev
       openbao-injection: enabled  # Agent Injector 활성화 (필요 시)
       istio-injection: enabled  # Istio sidecar 주입 활성화
   ```

2. **네임스페이스 레이블 규칙**:
   - `managed-by: scp-gitops` — 이 시스템으로 관리
   - `environment: {dev|staging|prod}` — 환경 레이블
   - `openbao-injection: enabled` — OpenBao Agent Injector 활성화
   - `istio-injection: enabled` — Istio sidecar 자동 주입

### Common Patterns

**시스템 네임스페이스**:
- argocd, cert-manager, cnpg-system, external-secrets, istio-system, monitoring, registry-mirror, openbao, vault 등
- 플랫폼 서비스가 배포되는 위치

**애플리케이션 네임스페이스**:
- dev-apps, staging-apps, prod-apps
- 사용자 애플리케이션이 배포되는 위치

**특수 네임스페이스**:
- kube-system, default 등은 SKE에서 사전 생성 (확장만 관리)

## Dependencies

### Internal

- 모든 cluster-services 네임스페이스 (사전 생성 필수)
- **rbac**: RBAC 정책이 적용되는 네임스페이스
- **network-policies**: NetworkPolicy가 적용되는 네임스페이스
- **cert-manager**, **openbao**: Agent Injector 활성화 네임스페이스

### External

- **SCP SKE**: 클러스터 인프라

## Service Integration Points

**Istio sidecar 주입**:
- `istio-injection: enabled` 레이블이 있는 네임스페이스
- Istio가 자동으로 Pod에 사이드카 주입

**OpenBao Agent Injector**:
- `openbao-injection: enabled` 레이블이 있는 네임스페이스
- 네임스페이스 내 Pod에 자동으로 Agent sidecar 주입 (어노테이션 필요)

**RBAC 적용**:
- RoleBinding이 네임스페이스별로 정의됨

## Common Issues & Solutions

**Istio sidecar 주입 안 됨**
```bash
# 네임스페이스 레이블 확인
kubectl get ns {ns-name} --show-labels

# istio-injection 레이블 추가
kubectl label ns {ns-name} istio-injection=enabled
```

**OpenBao Agent Injector 미작동**
```bash
# 네임스페이스 레이블 확인
kubectl get ns {ns-name} --show-labels | grep openbao-injection

# 레이블 추가
kubectl label ns {ns-name} openbao-injection=enabled
```

**RBAC 권한 오류**
- 네임스페이스 레이블과 RoleBinding의 namespace 필드 일치 확인

**네임스페이스 삭제 불가**
```bash
# 종료 중인 리소스 확인
kubectl get all -n {ns-name}

# 강제 삭제 (주의)
kubectl delete namespace {ns-name} --grace-period=0 --force
```
