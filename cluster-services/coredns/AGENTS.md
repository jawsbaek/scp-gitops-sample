<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# coredns

## Purpose

SCP 내부 도메인(`*.scp.internal`) 및 주요 인프라 호스트(`harbor.scp.internal`, `gitlab.scp.internal`)에 대한 DNS 해석을 커스터마이징합니다.
클러스터 내부 Pod의 DNS 쿼리를 interceptor하여 환경별로 다른 DNS 서버로 포워딩합니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `coredns-custom-cm.yaml` | CoreDNS 커스텀 ConfigMap (Corefile 오버라이드) |
| `kustomization.yaml` | 리소스 묶음 |
| `README.md` | DNS 서버 블록 설명 및 환경별 차이점 |

## For AI Agents

### Working In This Directory

1. **DNS 포워딩 설정 수정**: `coredns-custom-cm.yaml`에서:
   - SCP 내부 DNS 서버 IP: `__SCP_DNS_SERVER_1__`, `__SCP_DNS_SERVER_2__`
   - Harbor 호스트 IP: `__HARBOR_INTERNAL_IP__`
   - GitLab 호스트 IP: `__GITLAB_INTERNAL_IP__`
   
   이 플레이스홀더는 환경별 kustomize 오버레이에서 실제 IP로 교체합니다.

2. **새 도메인 추가**: Corefile에 새로운 서버 블록 추가:
   ```
   my-domain.internal:53 {
     forward . 10.0.0.10:53
     cache 30
   }
   ```

### Common Patterns

**DNS 포워딩 계층**:
1. Pod DNS 쿼리
2. CoreDNS (kube-system)
3. 특정 도메인에 대해 SCP DNS 또는 직접 호스트 해석

**캐싱**:
- 기본 30초 캐시로 DNS 부하 감소

## Dependencies

### Internal

- **namespaces**: kube-system 네임스페이스 (CoreDNS는 SKE에서 자동 설정)
- **registry-mirror**: Harbor DNS 해석이 정상이어야 이미지 풀 가능
- **argocd**: GitLab 저장소 접근에 DNS 해석 필요

### External

- **SCP 내부 DNS**: `*.scp.internal` 쿼리 처리
- **Harbor**: 내부 호스트 IP
- **GitLab**: 내부 호스트 IP

## Service Integration Points

**이미지 풀 (registry-mirror)**:
- harbor.scp.internal 호스트 해석이 선행되어야 containerd 미러 설정 동작

**저장소 접근 (argocd)**:
- gitlab.scp.internal 호스트 해석이 필요

**내부 DNS (openbao, service-mesh 등)**:
- `*.vault.svc.cluster.local`, `*.istio-system.svc.cluster.local` 기본 해석

## Common Issues & Solutions

**harbor.scp.internal 해석 실패**
```bash
# coredns-custom ConfigMap 확인
kubectl get configmap coredns-custom -n kube-system

# __HARBOR_INTERNAL_IP__ 플레이스홀더가 실제 IP로 교체되었는지 확인
kubectl get configmap coredns-custom -n kube-system -o yaml | grep -A5 harbor
```

**scp.internal 포워딩 응답 없음**
- SCP DNS 서버 IP 접근 가능 여부 확인 (네트워크 정책)
- allow-dns NetworkPolicy 적용 여부 확인

**DNS 쿼리 지연**
- CoreDNS 캐시 크기 또는 포워딩 대상 DNS 서버 상태 확인

**설정 변경 후 반영 안 됨**
```bash
# CoreDNS 재시작 (자동 리로드 미지원 환경)
kubectl rollout restart deployment/coredns -n kube-system
```
