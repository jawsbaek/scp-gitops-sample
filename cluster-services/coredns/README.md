# coredns

## 목적 및 역할

SCP 내부 도메인(`*service.example.internal`) 및 주요 인프라 호스트(`registry.example.com`, `git.example.com`)에 대한 DNS 해석을 커스터마이징합니다.
SCP SKE 클러스터의 기본 CoreDNS ConfigMap에 추가 서버 블록을 덮어씌워 내부 도메인 포워딩을 설정합니다.

```
Pod DNS 쿼리
    │
    ▼
CoreDNS (kube-system)
    │
    ├─▶ *service.example.internal      → SCP 내부 DNS 서버 (__SCP_DNS_SERVER_1__, __SCP_DNS_SERVER_2__)로 포워딩
    ├─▶ registry.example.com → 직접 호스트 해석 (__HARBOR_INTERNAL_IP__)
    ├─▶ git.example.com → 직접 호스트 해석 (__GITLAB_INTERNAL_IP__)
    └─▶ 그 외               → 기본 업스트림 DNS
```

## 파일 설명

| 파일 | 설명 |
|------|------|
| `coredns-custom-cm.yaml` | CoreDNS 커스텀 ConfigMap (`coredns-custom`, `kube-system` 네임스페이스) — SCP 내부 도메인 포워딩 및 harbor/gitlab 호스트 직접 해석 설정 |
| `kustomization.yaml` | 리소스 묶음 |

## DNS 서버 블록 설명

### scp.internal 포워딩

```
scp.internal:53 {
    errors
    cache 30
    forward . __SCP_DNS_SERVER_1__ __SCP_DNS_SERVER_2__ {
        prefer_udp
    }
}
```

`*service.example.internal` 쿼리를 SCP 내부 DNS 서버 2대로 포워딩합니다. 30초 캐시를 적용합니다.

### harbor/gitlab 직접 해석

```
registry.example.com:53 {
    errors
    hosts {
        __HARBOR_INTERNAL_IP__ registry.example.com
        fallthrough
    }
    cache 30
}
```

컨테이너 이미지 풀(pull) 시 CoreDNS가 `registry.example.com`을 직접 IP로 해석하여 외부 DNS 의존성을 제거합니다.

> **주의**: `__SCP_DNS_SERVER_1__`, `__SCP_DNS_SERVER_2__`, `__HARBOR_INTERNAL_IP__`, `__GITLAB_INTERNAL_IP__` 플레이스홀더는 환경별 kustomize 오버레이에서 반드시 실제 IP로 교체해야 합니다. 이 파일에 직접 실제 IP를 커밋하지 마세요.

## 환경별 차이점

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| SCP DNS 서버 IP | 환경별 상이 | 환경별 상이 | 환경별 상이 |
| harbor IP | 환경별 상이 | 환경별 상이 | 환경별 상이 |
| gitlab IP | 환경별 상이 | 환경별 상이 | 환경별 상이 |

환경별 IP는 ArgoCD ApplicationSet의 `kustomize.patches` 또는 별도 오버레이로 주입하는 것을 권장합니다.

## 연동 컴포넌트

- **registry-mirror** (`cluster-services/registry-mirror/`): `registry.example.com` DNS 해석이 정상이어야 containerd 미러 설정이 동작함
- **openbao** (`cluster-services/openbao/`): `openbao.vault.svc.cluster.local` 내부 DNS 해석 (기본 CoreDNS 처리)
- **argocd** (`cluster-services/argocd/`): `git.example.com` 저장소 접근에 DNS 해석 필요

## 헬스 체크 및 검증 명령어

```bash
# CoreDNS Pod 상태 확인
kubectl get pods -n kube-system -l k8s-app=kube-dns

# coredns-custom ConfigMap 확인
kubectl get configmap coredns-custom -n kube-system -o yaml

# DNS 해석 테스트 (임시 Pod 사용)
kubectl run dns-test --rm -it \
  --image=registry.example.com/curlimages/curl:latest \
  --restart=Never -- nslookup registry.example.com

# scp.internal 포워딩 테스트
kubectl run dns-test --rm -it \
  --image=registry.example.com/curlimages/curl:latest \
  --restart=Never -- nslookup vault.service.example.internal

# CoreDNS 로그 확인 (errors 플러그인)
kubectl logs -n kube-system -l k8s-app=kube-dns --tail=50

# CoreDNS 설정 덤프 (실제 적용된 Corefile 확인)
kubectl get configmap coredns -n kube-system -o jsonpath='{.data.Corefile}'
```

## 자주 발생하는 문제 해결

### registry.example.com 해석 실패

```bash
# coredns-custom ConfigMap이 적용되었는지 확인
kubectl get configmap coredns-custom -n kube-system

# ConfigMap 적용 후 CoreDNS 재시작 필요 여부 확인
# (일부 SKE 버전에서는 자동 리로드가 지원되지 않음)
kubectl rollout restart deployment/coredns -n kube-system

# __HARBOR_INTERNAL_IP__ 플레이스홀더가 실제 harbor 서버 IP로 교체되었는지 확인
# kustomize 오버레이 또는 bootstrap 스크립트에서 교체 필요
```

### scp.internal 포워딩 응답 없음

```bash
# SCP DNS 서버 IP 접근 가능 여부 확인 (네트워크 정책 영향 가능)
kubectl run net-test --rm -it \
  --image=registry.example.com/curlimages/curl:latest \
  --restart=Never -- nc -zv __SCP_DNS_SERVER_1__ 53

# allow-dns NetworkPolicy가 적용되어 있는지 확인
kubectl get networkpolicy allow-dns -A
```

### 설정 변경 후 반영 안 됨

SKE의 CoreDNS는 ConfigMap 변경을 자동으로 감지합니다. 즉시 반영이 필요한 경우:

```bash
kubectl rollout restart deployment/coredns -n kube-system
kubectl rollout status deployment/coredns -n kube-system
```
