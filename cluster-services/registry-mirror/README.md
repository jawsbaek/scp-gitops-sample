# registry-mirror

## 목적 및 역할

SCP Container Registry(SCR)를 containerd 미러로 설정하여, 클러스터 내 모든 노드에서 `registry.example.com`을 통해 이미지를 가져오도록 합니다.
외부 레지스트리 직접 접근을 차단하고, SCP 내부 Harbor 프록시를 유일한 이미지 소스로 강제합니다.

```
containerd (각 노드)
    │
    ├─▶ registry.example.com (미러 우선 조회)
    │         │
    │         └─▶ SCR Private Endpoint (SCP 내부 레지스트리)
    │
    └─▶ 외부 레지스트리 (차단)
```

## 파일 설명

| 파일 | 설명 |
|------|------|
| `scp-registry-config.yaml` | SCR Private Endpoint 주소를 담은 ConfigMap (실제 값은 ArgoCD ApplicationSet에서 패치로 주입) |
| `containerd-mirror-daemonset.yaml` | 모든 노드에 containerd 미러 설정을 적용하는 DaemonSet |
| `harbor-proxy-project-job.yaml` | Harbor 프록시 프로젝트 초기 생성 Job |
| `argocd-application.yaml` | 이 컴포넌트를 관리하는 ArgoCD Application 정의 |

## SCR Private Endpoint 설정

`scp-registry-config.yaml`의 `endpoint` 값은 실제 환경의 SCR Private Endpoint로 교체해야 합니다:

```
형식: <registry-name>-<resource-id-short>.scr.private.<region>service.example-cloud.com
확인: SCP 콘솔 → Container Registry → 해당 레지스트리 → Private endpoint
```

ArgoCD ApplicationSet에서 환경별로 자동 주입하는 방법:

```yaml
# ApplicationSet의 generators에서 환경별 값 주입
parameters:
  - name: scp_scr_endpoint
    value: "service.example-cloud.com"
```

## 환경별 차이점

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| SCR Endpoint | dev 전용 SCR | staging 전용 SCR | prod 전용 SCR |
| 미러 적용 범위 | 전체 노드 (DaemonSet) | 전체 노드 (DaemonSet) | 전체 노드 (DaemonSet) |
| 외부 레지스트리 접근 | 차단 | 차단 | 차단 |

## 연동 컴포넌트

- **coredns** (`cluster-services/coredns/`): `registry.example.com` DNS 해석이 선행되어야 미러 설정이 동작
- **argocd-image-updater** (`cluster-services/argocd-image-updater/`): Image Updater도 동일하게 `registry.example.com`만 접근하도록 레지스트리 설정
- **namespaces** (`cluster-services/namespaces/`): `registry-mirror` 네임스페이스가 사전 생성되어 있어야 함

## 헬스 체크 및 검증 명령어

```bash
# DaemonSet 상태 확인 (모든 노드에 배포되어야 함)
kubectl get daemonset -n registry-mirror
kubectl get pods -n registry-mirror -o wide

# 특정 노드의 containerd 미러 설정 확인
kubectl debug node/<노드명> -it --image=registry.example.com/curlimages/curl:latest -- \
  cat /etc/containerd/config.toml

# 미러를 통한 이미지 풀 테스트
kubectl run pull-test --rm -it \
  --image=registry.example.com/curlimages/curl:latest \
  --restart=Never -- echo "이미지 풀 성공"

# SCR ConfigMap 확인
kubectl get configmap scp-registry-config -n registry-mirror -o yaml

# Harbor 프록시 프로젝트 Job 완료 여부 확인
kubectl get job -n registry-mirror
```

## 자주 발생하는 문제 해결

### 이미지 풀 실패 (ImagePullBackOff)

```bash
# Pod 이벤트에서 오류 메시지 확인
kubectl describe pod <pod명> -n <네임스페이스>

# containerd 미러 설정 적용 여부 확인
# DaemonSet Pod가 해당 노드에 Running인지 확인
kubectl get pods -n registry-mirror -o wide | grep <노드명>

# DNS 해석 확인 (registry.example.com)
kubectl run dns-test --rm -it \
  --image=registry.example.com/curlimages/curl:latest \
  --restart=Never -- nslookup registry.example.com
```

### SCR Endpoint 미설정

`scp-registry-config.yaml`의 endpoint가 `REPLACE_WITH_SCR_PRIVATE_ENDPOINT`인 경우:

```bash
# SCP 콘솔에서 실제 Endpoint 확인 후 ArgoCD ApplicationSet 파라미터 업데이트
kubectl get configmap scp-registry-config -n registry-mirror -o jsonpath='{.data.endpoint}'
```

### DaemonSet Pod가 일부 노드에만 배포됨

```bash
# 노드 테인트/레이블 확인
kubectl get nodes --show-labels
kubectl describe node <문제 노드명> | grep Taints

# DaemonSet의 tolerations 확인
kubectl describe daemonset -n registry-mirror
```
