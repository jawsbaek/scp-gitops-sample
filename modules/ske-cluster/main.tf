# SKE 클러스터 모듈 - Samsung Kubernetes Engine
# SCP Provider v2를 사용하여 관리형 Kubernetes 클러스터와 노드 풀을 생성합니다.

terraform {
  required_version = ">= 1.11.0"
  required_providers {
    samsungcloudplatformv2 = {
      source = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
    }
  }
}

locals {
  node_pools = [
    for pool in var.node_pools : {
      name             = pool.name
      node_count       = pool.node_count
      server_type_id   = pool.node_spec
      volume_size      = pool.disk_size
      volume_type_name = pool.disk_type
      is_auto_scale    = pool.auto_scale
      min_node_count   = pool.min_node_count
      max_node_count   = pool.max_node_count
      image_os         = lower(coalesce(try(pool.image_os, null), split(" ", pool.os_type)[0]))
      image_os_version = coalesce(try(pool.image_os_version, null), split(" ", pool.os_type)[1])
      keypair_name     = coalesce(try(pool.keypair_name, null), var.default_keypair_name)
      labels_list      = [for k, v in pool.labels : { key = k, value = v }]
      taints_list      = [for t in pool.taints : { key = t.key, value = t.value, effect = t.effect }]
    }
  ]
}

# SKE 클러스터용 파일스토리지 볼륨 (필수 — volume_id 참조용)
resource "samsungcloudplatformv2_filestorage_volume" "ske" {
  name      = "${var.environment}_ske_fs"
  protocol  = "NFS"
  type_name = "HDD"

  tags = merge(var.tags, {
    Name        = "${var.environment}-ske-filestorage"
    environment = var.environment
    managed-by  = "terraform"
  })

  lifecycle {
    # SCP가 usage 단위를 자동 변환함 (MB → 다른 단위) — provider 버그로 drift 무시
    # tags 변경 시 provider가 access_rules 재동기화를 시도하므로 ignore
    ignore_changes = [usage, tags, access_rules]
  }
}

# SKE 클러스터 생성
resource "samsungcloudplatformv2_ske_cluster" "main" {
  name                              = var.cluster_name
  kubernetes_version                = var.k8s_version
  vpc_id                            = var.vpc_id
  subnet_id                         = var.subnet_id
  volume_id                         = var.cluster_volume_id != "" ? var.cluster_volume_id : samsungcloudplatformv2_filestorage_volume.ske.id
  security_group_id_list            = var.security_group_id_list
  cloud_logging_enabled             = var.logging_enabled
  service_watch_logging_enabled     = var.monitoring_enabled
  public_endpoint_access_control_ip = length(var.authorized_ip_ranges) > 0 ? var.authorized_ip_ranges[0] : ""

  tags = merge(var.tags, {
    Name        = var.cluster_name
    environment = var.environment
    managed-by  = "terraform"
  })

  depends_on = [samsungcloudplatformv2_filestorage_volume.ske]

  lifecycle {
    # 프로덕션 SKE 클러스터 삭제 방지 (CLAUDE.md 보안 요구사항)
    # dev/staging 환경에서 삭제가 필요한 경우 이 값을 수동으로 false로 변경 필요
    prevent_destroy = true
  }
}

# 노드 풀 생성 (복수의 노드 풀 지원)
resource "samsungcloudplatformv2_ske_nodepool" "main" {
  count = length(local.node_pools)

  cluster_id         = samsungcloudplatformv2_ske_cluster.main.id
  name               = local.node_pools[count.index].name
  kubernetes_version = var.k8s_version
  server_type_id     = local.node_pools[count.index].server_type_id
  image_os           = local.node_pools[count.index].image_os
  image_os_version   = local.node_pools[count.index].image_os_version
  keypair_name       = local.node_pools[count.index].keypair_name
  is_auto_scale      = local.node_pools[count.index].is_auto_scale
  is_auto_recovery   = var.node_auto_recovery
  volume_size        = local.node_pools[count.index].volume_size
  volume_type_name   = local.node_pools[count.index].volume_type_name
  desired_node_count = local.node_pools[count.index].node_count
  min_node_count     = local.node_pools[count.index].min_node_count
  max_node_count     = local.node_pools[count.index].max_node_count

  labels = local.node_pools[count.index].labels_list
  taints = local.node_pools[count.index].taints_list

  depends_on = [samsungcloudplatformv2_ske_cluster.main]

  lifecycle {
    # SCP provider 버그: desired_node_count를 실제값(1)로 반환하여 drift 발생
    ignore_changes = [desired_node_count]
  }
}
