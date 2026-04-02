<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# rbac

## Purpose

SCP GitOps 클러스터의 역할 기반 접근 제어(RBAC)를 선언적으로 관리합니다.
최소 권한 원칙에 따라 팀별·환경별로 세분화된 권한을 부여합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `cluster-roles.yaml` | ClusterRole/Role 정의 (5종 역할) |
| `service-accounts.yaml` | 각 팀 ServiceAccount 정의 |
| `platform-admin-binding.yaml` | platform-admin → cluster-admin |
| `dev-team-binding.yaml` | dev 팀 RoleBinding |
| `staging-team-binding.yaml` | staging 팀 RoleBinding |
| `prod-team-binding.yaml` | prod 팀 RoleBinding |
| `kustomization.yaml` | 전체 리소스 묶음 |

## For AI Agents

### Working In This Directory

1. **새 역할 추가**: `cluster-roles.yaml`에서:
   ```yaml
   apiVersion: rbac.authorization.k8s.io/v1
   kind: ClusterRole
   metadata:
     name: my-custom-role
   rules:
     - apiGroups: ["apps"]
       resources: ["deployments"]
       verbs: ["get", "list", "create"]
   ```

2. **새 팀 RoleBinding 추가**: 환경별 바인딩 파일 생성:
   ```yaml
   subjects:
     - kind: Group
       name: "scp-iam-group:my-team"
   roleRef:
     kind: Role
     name: my-custom-role
   ```

3. **권한 검증**:
   ```bash
   kubectl auth can-i create deployments -n dev-apps \
     --as=system:user:user@example.com
   ```

### Common Patterns

**역할 계층**:
- platform-admin → cluster-admin (모든 권한)
- scp-infra-team → 전체 읽기 + dev/staging 쓰기 + prod exec
- scp-dev-team → dev-apps 전체 + staging-apps 읽기
- scp-prod-ops → prod-apps 전체
- scp-monitoring → 메트릭 읽기

**SCP IAM 연동**:
- Subject: `kind: Group`, `name: "scp-iam-group:{group-name}"`
- SCP IAM 그룹이 Kubernetes RBAC Subject로 매핑됨

**비상 접근 (Break-glass)**:
- platform-admin만 모든 권한 (감사 로그 필수)

## Dependencies

### Internal

- **namespaces**: RBAC이 적용되는 네임스페이스 (dev-apps, staging-apps, prod-apps, monitoring)
- **argocd**: ArgoCD ServiceAccount의 배포 권한
- **monitoring**: scp-monitoring 역할의 메트릭 접근 권한

### External

- **SCP IAM**: RBAC Subject 소스

## Service Integration Points

**kubectl 직접 접근**:
- 팀별 사용자가 kubectl로 리소스 접근
- 권한에 따라 dev/staging/prod 환경 격리

**ArgoCD 배포**:
- argocd-application-controller SA의 배포 권한

**모니터링 메트릭**:
- scp-monitoring 역할이 메트릭 엔드포인트 스크레이핑

## Common Issues & Solutions

**Forbidden 오류**
```bash
# 현재 사용자 및 컨텍스트 확인
kubectl config current-context
kubectl config view --minify

# 권한 확인
kubectl auth can-i <verb> <resource> -n <ns> --as=<user>

# RoleBinding 확인
kubectl describe rolebinding <name> -n <ns>
```

**prod 배포 ArgoCD 실패**
```bash
# ArgoCD ServiceAccount 권한 확인
kubectl auth can-i create deployments -n prod-apps \
  --as=system:serviceaccount:argocd:argocd-application-controller

# argocd-application-controller RoleBinding 확인
kubectl describe rolebinding argocd-prod-ops -n prod-apps
```

**ServiceAccount 토큰 만료**
```bash
# 명시적 토큰 생성 (Kubernetes 1.24+)
kubectl create token <sa-name> -n <ns> --duration=1h
```

**SCP IAM 그룹 매핑 미작동**
```bash
# SCP IAM 그룹명과 RoleBinding Subject 이름 일치 확인
kubectl get rolebinding <name> -n <ns> -o yaml | grep -A2 subjects

# SCP IAM에서 실제 그룹명 확인
```
