# rbac

## 목적 및 역할

SCP GitOps 클러스터의 역할 기반 접근 제어(RBAC)를 선언적으로 관리합니다.
최소 권한 원칙(Principle of Least Privilege)에 따라 팀별·환경별로 세분화된 권한을 부여합니다.

```
ClusterRole / Role 정의 (cluster-roles.yaml)
        │
        ├─▶ platform-admin    → cluster-admin (ClusterRoleBinding)
        ├─▶ scp-infra-team    → 전체 읽기 + dev/staging 쓰기 + prod exec
        ├─▶ scp-dev-team      → dev-apps 전체 + staging-apps 읽기
        ├─▶ scp-prod-ops      → prod-apps 전체 운영
        └─▶ scp-monitoring    → 전체 메트릭 읽기
```

## 파일 설명

| 파일 | 설명 |
|------|------|
| `cluster-roles.yaml` | ClusterRole/Role 정의 4종 (scp-infra-team, scp-dev-team, scp-dev-team-readonly, scp-prod-ops, scp-monitoring) |
| `service-accounts.yaml` | 각 팀 ServiceAccount 정의 |
| `platform-admin-binding.yaml` | platform-admin → cluster-admin ClusterRoleBinding |
| `dev-team-binding.yaml` | dev 팀 → scp-dev-team (dev-apps) + scp-dev-team-readonly (staging-apps) RoleBinding |
| `staging-team-binding.yaml` | staging 팀 권한 바인딩 |
| `prod-team-binding.yaml` | prod-ops 팀 → scp-prod-ops (prod-apps) RoleBinding |
| `kustomization.yaml` | 전체 리소스 묶음 |

## 역할 권한 매트릭스

| 역할 | dev-apps | staging-apps | prod-apps | 클러스터 전체 |
|------|----------|--------------|-----------|---------------|
| platform-admin | 전체 | 전체 | 전체 | 전체 (cluster-admin) |
| scp-infra-team | 전체 읽기 + 워크로드 쓰기 | 전체 읽기 + 워크로드 쓰기 | 읽기 + exec | 전체 읽기 |
| scp-dev-team | 전체 | 읽기 + 로그 | 없음 | 없음 |
| scp-prod-ops | 없음 | 없음 | 전체 | 없음 |
| scp-monitoring | 없음 | 없음 | 없음 | 메트릭 읽기 |

## 환경별 차이점

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| dev 팀 쓰기 권한 | 전체 | 없음 (읽기만) | 없음 |
| prod 배포 | GitOps (ArgoCD 수동 승인) | GitOps (자동) | GitOps (수동 승인) |
| 비상 접근(Break-glass) | platform-admin | platform-admin | platform-admin + 감사 로그 필수 |

## SCP IAM 연동

SCP IAM 사용자/그룹은 Kubernetes RBAC Subject로 매핑됩니다:

```yaml
# 예시: dev 팀 RoleBinding
subjects:
  - kind: Group
    name: "scp-iam-group:dev-team"   # SCP IAM 그룹명
    apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: Role
  name: scp-dev-team
  apiGroup: rbac.authorization.k8s.io
```

## 연동 컴포넌트

- **namespaces** (`cluster-services/namespaces/`): RBAC이 적용되는 네임스페이스 사전 생성 필요
- **ArgoCD** (`cluster-services/argocd/`): ArgoCD는 자체 RBAC 정책(`argocd-rbac-cm`)을 별도 관리. 이 디렉토리의 RBAC은 kubectl 직접 접근 제어
- **monitoring/signoz** (`cluster-services/monitoring/signoz/`): `scp-monitoring` ClusterRole로 메트릭 스크레이핑 허용

## 헬스 체크 및 검증 명령어

```bash
# ClusterRole/Role 목록 확인
kubectl get clusterrole | grep scp-
kubectl get role -A | grep scp-

# 바인딩 확인
kubectl get clusterrolebinding | grep scp-
kubectl get rolebinding -A | grep scp-

# 특정 사용자/ServiceAccount 권한 확인
kubectl auth can-i --list --as=<사용자명>
kubectl auth can-i --list --as=<사용자명> -n dev-apps

# 특정 작업 허용 여부 확인
kubectl auth can-i delete pods -n prod-apps --as=<dev팀 사용자명>
# Expected: no

kubectl auth can-i delete pods -n dev-apps --as=<dev팀 사용자명>
# Expected: yes

# ServiceAccount 목록 확인
kubectl get serviceaccount -A | grep -v default
```

## 자주 발생하는 문제 해결

### "Forbidden" 오류 발생 시

```bash
# 현재 컨텍스트 사용자 확인
kubectl config current-context
kubectl config view --minify

# 해당 작업 권한 확인
kubectl auth can-i <동사> <리소스> -n <네임스페이스> --as=<사용자>

# RoleBinding에 Subject가 올바르게 설정되었는지 확인
kubectl describe rolebinding <이름> -n <네임스페이스>
```

### prod 배포가 ArgoCD에서 실패

ArgoCD의 ServiceAccount에 prod-apps 배포 권한이 없는 경우:

```bash
# ArgoCD application controller ServiceAccount 권한 확인
kubectl auth can-i create deployments -n prod-apps \
  --as=system:serviceaccount:argocd:argocd-application-controller
```

### ServiceAccount Token 만료

Kubernetes 1.24+ 에서는 자동 마운트 토큰이 단기 토큰으로 변경되었습니다:

```bash
# 명시적 토큰 생성 (필요 시)
kubectl create token <serviceaccount명> -n <네임스페이스> --duration=1h
```
