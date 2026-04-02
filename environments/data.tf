# SCP 플랫폼 이미지 동적 조회
# Ubuntu 24.04 "일반" 이미지를 우선 조회합니다.
# bastion_image_id / ubuntu_image_id 를 tfvars에 명시하면 해당 값이 우선 사용됩니다.

data "samsungcloudplatformv2_virtualserver_images" "ubuntu_24_04" {
  # 일반 VM용 Ubuntu 24.04 이미지 조회
  filter {
    name      = "name"
    values    = ["^[Uu]buntu[[:space:]]+24\\.04$"]
    use_regex = true
  }
}

# EPAS(PostgreSQL) 엔진 버전 동적 조회
# 결과: .contents[*].id 에서 최신 버전 ID 사용
# epas_engine_version_id를 dev.tfvars에 명시하면 해당 값 우선 사용됩니다.
data "samsungcloudplatformv2_postgresql_engine_version" "epas" {
}

# Redis(Cachestore) 엔진 버전 동적 조회
# 결과: .contents[*].id 에서 최신 버전 ID 사용
# redis_engine_version_id를 dev.tfvars에 명시하면 해당 값 우선 사용됩니다.
data "samsungcloudplatformv2_cachestore_engine_version" "redis" {
}

# SKE 지원 Kubernetes 버전 동적 조회
data "samsungcloudplatformv2_ske_kubernetes_versions" "versions" {
  region = var.region
}

# 기존 서버 목록 조회 (server_type_id 형식 확인용)
data "samsungcloudplatformv2_virtualserver_servers" "existing" {
}
