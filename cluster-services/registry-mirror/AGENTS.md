<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# registry-mirror

## Purpose

SCP Container Registry(SCR)를 containerd 미러로 설정합니다.
클러스터 내 모든 노드에서 `harbor.scp.internal`을 통해 이미지를 가져오도록 강제하며, 외부 레지스트리 직접 접근을 차단합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `scp-registry-config.yaml` | SCR Private Endpoint를 담은 ConfigMap |
| `containerd-mirror-daemonset.yaml` | 모든 노드에 containerd 미러 설정을 적용하는 DaemonSet |
| `harbor-proxy-project-job.yaml` | Harbor 프록시 프로젝트 초기 생성 Job |
| `argocd-application.yaml` | ArgoCD Application 정의 |
| `namespace.yaml` | registry-mirror 네임스페이스 |
| `kustomization.yaml` | 리소스 묶음 |
| `README.md` | SCR Endpoint 설정 및 트러블슈팅 |

## For AI Agents

### Working In This Directory

1. **SCR Endpoint 설정**: `scp-registry-config.yaml`에서:
   ```yaml
   data:
     endpoint: my-registry-abc123.scr.private.kr-west1.e.samsungsdscloud.com
   ```
   
   ArgoCD ApplicationSet에서 환경별로 자동 주입하는 방법:
   ```yaml
   parameters:
     - name: scp_scr_endpoint
       value: "my-registry-abc123.scr.private.kr-west1.e.samsungsdscloud.com"
   ```

2. **DaemonSet 상태 확인**: 모든 노드에 배포되는지 검증

### Common Patterns

**containerd 미러 설정**:
- 각 노드의 `/etc/containerd/config.toml`에 미러 설정 주입
- DaemonSet이 hostPath 마운트로 파일 수정

**이미지 풀 흐름**:
1. Pod에서 `harbor.scp.internal/my-image:tag` 요청
2. containerd가 미러 설정을 확인
3. Harbor를 통해 SCR Private Endpoint로 리다이렉트
4. 이미지 다운로드

**외부 레지스트리 차단**:
- 미러 설정이 없는 레지스트리는 접근 불가
- 정책상 `harbor.scp.internal` 전용

## Dependencies

### Internal

- **coredns**: `harbor.scp.internal` DNS 해석 필수
- **namespaces**: registry-mirror 네임스페이스 사전 생성
- **network-policies**: DaemonSet이 SCR Endpoint 접근 가능해야 함

### External

- **SCP Container Registry**: SCR Private Endpoint
- **Harbor**: 프록시 프로젝트 및 이미지 미러링

## Service Integration Points

**이미지 풀**:
- 모든 Pod의 이미지 풀이 Harbor 미러를 통과

**ArgoCD Image Updater**:
- 동일하게 `harbor.scp.internal` 레지스트리 설정

**containerd 설정**:
- 노드별 containerd 재시작 (DaemonSet 자동 처리)

## Common Issues & Solutions

**이미지 풀 실패 (ImagePullBackOff)**
```bash
# Pod 이벤트 확인
kubectl describe pod {pod-name} -n {ns}

# DaemonSet 배포 여부 확인
kubectl get daemonset -n registry-mirror
kubectl get pods -n registry-mirror -o wide

# 특정 노드에 Pod이 배포되지 않았으면 테인트/레이블 확인
kubectl describe node {node-name} | grep -E "Taints|Labels"
```

**containerd 미러 설정 미적용**
```bash
# 노드 debug 접속하여 설정 확인
kubectl debug node/{node-name} -it --image=harbor.scp.internal/curlimages/curl:latest -- \
  cat /etc/containerd/config.toml | grep -A10 mirror

# 설정 적용 위해 containerd 재시작 (필요 시)
```

**DNS 해석 실패**
```bash
# CoreDNS ConfigMap 확인
kubectl get configmap coredns-custom -n kube-system

# harbor.scp.internal 호스트 해석 테스트
kubectl run dns-test --rm -it \
  --image=harbor.scp.internal/curlimages/curl:latest \
  --restart=Never -- nslookup harbor.scp.internal
```

**SCR Endpoint 미설정**
```bash
# ConfigMap 값 확인
kubectl get configmap scp-registry-config -n registry-mirror -o yaml

# 플레이스홀더가 실제 값으로 교체되었는지 확인
kubectl get configmap scp-registry-config -n registry-mirror \
  -o jsonpath='{.data.endpoint}'
```
