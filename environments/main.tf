# 환경 공통 메인 설정
# 공유 환경 모듈을 호출하여 인프라를 구성합니다.
# 환경별 값은 {env}.tfvars 파일에서 주입됩니다.

locals {
  common_tags = merge(var.common_tags, var.extra_tags, {
    environment = var.environment
    project     = "scp-gitops"
    region      = var.region
    managed-by  = "terraform"
    owner       = "platform-team"
  })

  # Ubuntu 24.04 이미지 ID
  # Data Source 결과가 비정상이면(0개/2개 이상) 검증된 기본 이미지 ID로 폴백합니다.
  _ubuntu_24_04_fallback_image_id = "b8cd519a-c8ce-4a51-ac8d-aab9888339bc"
  _ubuntu_24_04_image_candidates  = try(tolist(data.samsungcloudplatformv2_virtualserver_images.ubuntu_24_04.ids), [])
  _ubuntu_24_04_image_id          = length(local._ubuntu_24_04_image_candidates) == 1 ? local._ubuntu_24_04_image_candidates[0] : local._ubuntu_24_04_fallback_image_id

  # bastion_image_id / ubuntu_image_id 가 tfvars에서 명시되지 않으면 Ubuntu 24.04 사용
  effective_bastion_image_id = var.bastion_image_id != "" ? var.bastion_image_id : local._ubuntu_24_04_image_id
  effective_ubuntu_image_id  = var.ubuntu_image_id != "" ? var.ubuntu_image_id : local._ubuntu_24_04_image_id

}

resource "null_resource" "validate_vm_image_ids" {
  triggers = {
    bastion_image_id = local.effective_bastion_image_id
    ubuntu_image_id  = local.effective_ubuntu_image_id
  }

  lifecycle {
    precondition {
      condition     = trimspace(local.effective_bastion_image_id) != ""
      error_message = "bastion_image_id가 비어 있습니다. tfvars에 값을 설정하거나 data source 조회 결과를 확인하세요."
    }

    precondition {
      condition     = trimspace(local.effective_ubuntu_image_id) != ""
      error_message = "ubuntu_image_id가 비어 있습니다. tfvars에 값을 설정하거나 data source 조회 결과를 확인하세요."
    }
  }
}

module "environment" {
  source     = "../modules/environment"
  depends_on = [null_resource.validate_vm_image_ids]

  # 공통 설정
  region      = var.region
  account_id  = var.account_id
  environment = var.environment
  common_tags = local.common_tags

  # VPC
  vpc_name        = var.vpc_name
  vpc_cidr        = var.vpc_cidr
  public_subnets  = var.public_subnets
  private_subnets = var.private_subnets

  # 서브넷 역할 매핑 (이름 기반)
  k8s_subnet_name       = var.k8s_subnet_name
  db_subnet_name        = var.db_subnet_name
  proxy_subnet_name     = var.proxy_subnet_name
  k8s_node_subnet_names = var.k8s_node_subnet_names

  # 보안 그룹 CIDR
  k8s_cidr    = var.k8s_cidr
  db_cidr     = var.db_cidr
  public_cidr = var.public_cidr
  proxy_cidr  = var.proxy_cidr

  # 환경별 플래그
  enable_ha                = var.enable_ha
  enable_nat_gateway       = var.enable_nat_gateway
  enable_proxy_nat_gateway = var.enable_proxy_nat_gateway
  squid_enabled            = var.squid_enabled
  enable_user_lb           = var.enable_user_lb

  # SKE 클러스터
  cluster_name         = var.cluster_name
  k8s_version          = var.k8s_version
  node_pools           = var.node_pools
  cluster_volume_id    = var.cluster_volume_id
  default_keypair_name = var.default_keypair_name

  # 데이터베이스 (enable_epas/enable_redis=false이면 SCP DBaaS 미생성 → CNPG on K8s 사용)
  enable_epas                 = var.enable_epas
  enable_redis                = var.enable_redis
  db_spec                     = var.db_spec
  db_storage_size             = var.db_storage_size
  db_admin_password           = var.db_admin_password
  redis_spec                  = var.redis_spec
  epas_backup_retention_days  = var.epas_backup_retention_days
  redis_backup_retention_days = var.redis_backup_retention_days
  epas_engine_version_id      = length(data.samsungcloudplatformv2_postgresql_engine_version.epas.contents) > 0 ? data.samsungcloudplatformv2_postgresql_engine_version.epas.contents[0].id : ""
  redis_engine_version_id     = length(data.samsungcloudplatformv2_cachestore_engine_version.redis.contents) > 0 ? data.samsungcloudplatformv2_cachestore_engine_version.redis.contents[0].id : ""

  # Bastion / VM
  bastion_spec         = var.bastion_spec
  bastion_keypair_name = var.bastion_keypair_name
  bastion_image_id     = local.effective_bastion_image_id
  admin_cidr           = var.admin_cidr
  user_access_cidr     = var.user_access_cidr

  # Squid Proxy
  ubuntu_image_id    = local.effective_ubuntu_image_id
  squid_keypair_name = var.squid_keypair_name
  squid_spec         = var.squid_spec

  # 방화벽
  create_firewall = var.create_firewall
  # User LB IP: apply 1단계 후 콘솔에서 확인하여 tfvars에 입력
  user_lb_ip = var.user_lb_ip

}

# =============================================
# 핵심 리소스 삭제 방지 (Lifecycle Guard)
# enable_deletion_protection=true일 때만 생성 (프로덕션 전용)
# =============================================
resource "null_resource" "prod_guard" {
  count = var.enable_deletion_protection ? 1 : 0

  triggers = {
    vpc_id             = module.environment.vpc_id
    cluster_id         = module.environment.cluster_id
    epas_id            = module.environment.epas_id
    redis_id           = module.environment.redis_id
    bastion_k8s_mgr_id = module.environment.bastion_k8s_mgr_id
    bastion_db_id      = module.environment.bastion_db_id
    squid_lb_id        = module.environment.squid_lb_id
    user_lb_id         = module.environment.user_lb_id
    environment        = var.environment
    created_at         = timestamp()
  }

  lifecycle {
    ignore_changes = [triggers]

    prevent_destroy = true
  }
}
