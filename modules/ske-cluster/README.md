# SKE Cluster 모듈

SCP Samsung Kubernetes Engine(SKE) 클러스터와 노드 풀을 생성합니다.
클러스터 파일스토리지 볼륨을 자동 생성하며, 멀티 노드 풀 및 오토스케일링을 지원합니다.

---

## 생성 리소스

| SCP 리소스 | 설명 |
|-----------|------|
| `samsungcloudplatformv2_filestorage_volume` | SKE 클러스터용 NFS 파일스토리지 (필수) |
| `samsungcloudplatformv2_ske_cluster` | SKE 클러스터 본체 |
| `samsungcloudplatformv2_ske_nodepool` (count) | 노드 풀 (노드 풀 수만큼 생성) |

클러스터와 파일스토리지에 `lifecycle { prevent_destroy = true }`가 적용되어 있습니다.

---

## 입력 변수

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `cluster_name` | `string` | — | 필수 | SKE 클러스터 이름 |
| `k8s_version` | `string` | `"v1.33.5"` | 선택 | Kubernetes 버전 (`1.28` 또는 `v1.28.5` 형식) |
| `environment` | `string` | — | 필수 | 배포 환경 (`dev`, `staging`, `prod`) |
| `vpc_id` | `string` | — | 필수 | 클러스터가 배포될 VPC ID |
| `subnet_id` | `string` | — | 필수 | 컨트롤 플레인 서브넷 ID |
| `security_group_id_list` | `list(string)` | `[]` | 선택 | 클러스터에 적용할 보안 그룹 ID 목록 |
| `cluster_volume_id` | `string` | `""` | 선택 | 외부 파일스토리지 볼륨 ID (미설정 시 자동 생성) |
| `node_pools` | `list(object)` | — | 필수 | 노드 풀 설정 목록 (아래 스키마 참조) |
| `authorized_ip_ranges` | `list(string)` | `[]` | 선택 | API 서버 접근 허용 IP CIDR 목록 |
| `default_keypair_name` | `string` | `"default-keypair"` | 선택 | 노드 풀 기본 키페어 이름 |
| `node_auto_recovery` | `bool` | `true` | 선택 | 노드 자동 복구 활성화 여부 |
| `logging_enabled` | `bool` | `true` | 선택 | 클러스터 로깅 활성화 여부 |
| `monitoring_enabled` | `bool` | `true` | 선택 | 클러스터 모니터링 활성화 여부 |
| `tags` | `map(string)` | `{}` | 선택 | 공통 태그 |

### 노드 풀 객체 스키마

```hcl
object({
  name             = string                    # 노드 풀 이름
  node_count       = number                    # 초기 노드 수
  node_spec        = string                    # VM 서버 타입 (예: s1v4m8)
  os_type          = optional(string, "ubuntu 24.04")  # OS 타입 (공백으로 이름/버전 구분)
  image_os         = optional(string)          # 직접 지정 시 os_type보다 우선
  image_os_version = optional(string)          # 직접 지정 시 os_type보다 우선
  keypair_name     = optional(string)          # 미설정 시 default_keypair_name 사용
  disk_size        = optional(number, 104)     # 노드 디스크 크기 GB (SCP 최솟값 104)
  disk_type        = optional(string, "SSD")   # 디스크 타입
  auto_scale       = optional(bool, false)     # 오토스케일링 활성화
  min_node_count   = optional(number, 1)       # 오토스케일링 최솟값
  max_node_count   = optional(number, 5)       # 오토스케일링 최댓값
  labels           = optional(map(string), {}) # 노드 레이블
  taints = optional(list(object({              # 노드 테인트
    key    = string
    value  = string
    effect = string
  })), [])
})
```

---

## 출력 값

| 출력명 | 타입 | 설명 |
|--------|------|------|
| `cluster_id` | `string` | SKE 클러스터 ID |
| `cluster_name` | `string` | SKE 클러스터 이름 |
| `k8s_version` | `string` | 배포된 Kubernetes 버전 |
| `node_pool_ids` | `list(string)` | 생성된 노드 풀 ID 목록 |
| `node_pool_names` | `list(string)` | 생성된 노드 풀 이름 목록 |
| `filestorage_id` | `string` | SKE 클러스터용 파일스토리지 볼륨 ID |

---

## 사용 예시

### 단일 노드 풀

```hcl
module "ske_cluster" {
  source = "../modules/ske-cluster"

  cluster_name = "dev-cluster"
  k8s_version  = "v1.33.5"
  environment  = "dev"

  vpc_id                 = module.vpc.vpc_id
  subnet_id              = module.vpc.private_subnet_ids[0]
  security_group_id_list = [module.sg_k8s_nodes.security_group_id]

  default_keypair_name = "dev-bastion-keypair"

  node_pools = [
    {
      name       = "default"
      node_count = 2
      node_spec  = "s1v4m8"
      disk_size  = 104
      disk_type  = "SSD"
    }
  ]

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }
}
```

### 멀티 노드 풀 + 오토스케일링

```hcl
module "ske_cluster" {
  source = "../modules/ske-cluster"

  cluster_name = "prod-cluster"
  k8s_version  = "v1.33.5"
  environment  = "prod"

  vpc_id                 = module.vpc.vpc_id
  subnet_id              = module.vpc.private_subnet_ids[0]
  security_group_id_list = [module.sg_k8s_nodes.security_group_id]

  default_keypair_name = "prod-bastion-keypair"

  node_pools = [
    {
      name           = "system"
      node_count     = 2
      node_spec      = "s1v4m8"
      disk_size      = 104
      labels         = { role = "system" }
      taints = [{
        key    = "node-role"
        value  = "system"
        effect = "NoSchedule"
      }]
    },
    {
      name           = "app"
      node_count     = 3
      node_spec      = "s1v8m16"
      disk_size      = 200
      auto_scale     = true
      min_node_count = 2
      max_node_count = 10
      labels         = { role = "app" }
    }
  ]
}
```

---

## 주의사항 및 제약사항

- **파일스토리지**: 클러스터 생성에 파일스토리지 볼륨 ID가 필수입니다. `cluster_volume_id`를 미지정하면 `{environment}_ske_fs` 이름으로 NFS/HDD 볼륨이 자동 생성됩니다.
- **Provider 버그 - desired_node_count**: SCP Provider가 `desired_node_count`를 실제 값(1)으로 반환하는 버그가 있어 `ignore_changes`로 처리합니다. 노드 수 변경은 콘솔 또는 `-target` 옵션으로 진행하세요.
- **Provider 버그 - 파일스토리지**: `usage`, `tags`, `access_rules` 변경 시 drift가 발생합니다. `ignore_changes`로 처리되어 있습니다.
- **디스크 최솟값**: SCP SKE 노드 디스크는 최소 104GB입니다. 이 미만 값은 적용 시 오류가 발생합니다.
- **os_type 형식**: `"ubuntu 24.04"` 형식으로 공백을 기준으로 OS 이름과 버전을 구분합니다.
- **prevent_destroy**: SKE 클러스터 삭제는 모든 워크로드에 영향을 미칩니다. dev/staging에서 삭제가 필요한 경우 `prevent_destroy = false`로 변경 후 진행하고 반드시 복원하세요.
