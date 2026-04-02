<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# ske-cluster/

## Purpose

Samsung Kubernetes Engine(SKE) 클러스터 및 노드 풀을 생성합니다.
관리형 Kubernetes 서비스로 마스터 노드는 SCP에서 관리하고,
워커 노드는 다중 AZ에 분산되며 자동 스케일링을 지원합니다.

## Key Files

| File | Description |
|------|-------------|
| `main.tf` | SKE 클러스터, 파일스토리지(NFS), 노드 풀, 애드온 정의. node_pools를 로컬 변수로 변환 |
| `variables.tf` | cluster_name, k8s_version, node_pools (다중 설정), 애드온 옵션 등 |
| `outputs.tf` | 클러스터 엔드포인트, kubeconfig, 노드 풀 ID 출력 |

## Subdirectories

N/A

## For AI Agents

### Working In This Directory

- **SKE 클러스터**: `samsungcloudplatformv2_ske_cluster`
- **K8s 버전**: `v` 접두어 필수 (예: `v1.32.8`) — SCP 콘솔에서 지원 버전 확인
- **파일스토리지**: NFS 볼륨 (클러스터 필수 리소스)
- **노드 풀**: 다중 풀 지원 (GPU, 메모리 최적화 등 용도별)
- **자동 스케일링**: `is_auto_scale: true`, min/max 노드 수 설정

### Common Patterns

```hcl
# 클러스터 생성
variable "k8s_version" {
  description = "Kubernetes 버전 (v 접두어 필수, 예: v1.32.8)"
  type        = string
  
  validation {
    condition     = can(regex("^v\\d+\\.\\d+\\.\\d+$", var.k8s_version))
    error_message = "버전 형식: v1.32.8"
  }
}

# 노드 풀 설정 (다중 AZ)
variable "node_pools" {
  type = list(object({
    name            = string
    node_count      = number
    node_spec       = string  # s1v2m4, s1v4m8 등
    disk_size       = number  # GB
    disk_type       = string  # SSD, HDD
    auto_scale      = bool
    min_node_count  = number
    max_node_count  = number
    os_type         = string  # "Ubuntu 22.04", "Rocky 9" 등
    labels          = map(string)
    taints          = list(object({
      key    = string
      value  = string
      effect = string  # NoSchedule, NoExecute, PreferNoSchedule
    }))
  }))
}

# 환경별 설정 (dev.tfvars)
node_pools = [
  {
    name            = "system"
    node_count      = 2
    node_spec       = "s1v2m4"
    disk_size       = 100
    disk_type       = "HDD"
    auto_scale      = true
    min_node_count  = 2
    max_node_count  = 4
    os_type         = "Ubuntu 22.04"
    labels          = { role = "system" }
    taints          = []
  }
]
```

## Dependencies

### Internal
- `../vpc` (서브넷 ID)
- `../keypair` (노드 SSH 키페어)

### External
- **Provider**: `samsungcloudplatformv2` v3.1.7
- **파일스토리지**: SCP 파일스토리지 리소스 생성 (NFS 마운트용)

## Important Implementation Details

- **노드 풀 변환**: variable `node_pools` → `locals.node_pools` (이미지 OS 정규화)
- **K8s 버전 검증**: `validation` 블록으로 버전 형식 확인
- **os_type 파싱**: "Ubuntu 22.04" → image_os: "ubuntu", image_os_version: "22.04"
- **데이터 소스 참조**: OS별 공식 이미지 ID는 SCP 콘솔에서 확인 후 environment 변수로 주입

## Security Notes

- **네트워크 정책**: CNI 플러그인으로 Pod 간 트래픽 제어 (Calico 권장)
- **RBAC**: 기본 ServiceAccount 외 별도 역할 생성 (최소 권한)
- **Pod SecurityPolicy**: runAsNonRoot, readOnlyRootFilesystem 필수
- **이미지 레지스트리**: harbor.scp.internal 만 사용
- **애드온**: CoreDNS, kube-proxy 기본 포함. 필요시 Istio, cert-manager 추가

## 클러스터 접근

```bash
# kubeconfig 다운로드 (환경별)
aws s3 cp s3://terraform-state-bucket/dev/kubeconfig \
  ~/.kube/config-dev \
  --endpoint-url https://obs.kr-west1.samsungsdscloud.com

# 클러스터 접근
kubectl --kubeconfig ~/.kube/config-dev get nodes
```

## 주요 애드온

| 애드온 | 용도 |
|-------|------|
| CoreDNS | 서비스 디스커버리 (기본) |
| kube-proxy | 네트워크 프록시 (기본) |
| Calico | 네트워크 정책 (권장) |
| Istio | 서비스 메시 (cluster-services/service-mesh/) |
| cert-manager | TLS 인증서 자동화 (cluster-services/cert-manager/) |
