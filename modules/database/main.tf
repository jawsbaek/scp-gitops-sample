# 데이터베이스 모듈 - SCP DBaaS
# EPAS, Redis(Cachestore)를 조건부로 생성합니다.
# db_type 변수에 따라 해당 데이터베이스만 생성됩니다.

terraform {
  required_version = ">= 1.11.0"
  required_providers {
    samsungcloudplatformv2 = {
      source = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
    }
  }
}

locals {
  backup_option = {
    starting_time_hour       = var.backup_start_hour
    archive_frequency_minute = var.backup_frequency_minute
    retention_period_day     = var.backup_retention_days
  }

  epas_init_config_option = {
    audit_enabled          = var.epas_audit_enabled
    backup_option          = local.backup_option
    database_encoding      = var.db_encoding
    database_locale        = var.db_locale
    database_name          = var.db_name
    database_port          = var.db_port
    database_user_name     = var.db_admin_username
    database_user_password = var.db_admin_password
  }

  redis_init_config_option = {
    backup_option          = local.backup_option
    database_port          = var.db_port
    database_user_password = var.db_admin_password
    sentinel_port          = var.redis_sentinel_port
  }

  # EPAS용 instance_groups (role_type: ACTIVE / ACTIVE_STANDBY)
  db_instance_groups = [
    {
      role_type        = var.enable_ha ? "ACTIVE_STANDBY" : "ACTIVE"
      server_type_name = var.db_spec
      instances = [
        {
          role_type = "ACTIVE"
        }
      ]
      block_storage_groups = [
        {
          role_type   = "OS"
          size_gb     = var.storage_size
          volume_type = var.storage_type
        }
      ]
    }
  ]

  # Redis(Cachestore)용 instance_groups (role_type: MASTER / MASTER_REPLICA)
  redis_instance_groups = [
    {
      role_type        = var.enable_ha ? "MASTER_REPLICA" : "MASTER"
      server_type_name = var.db_spec
      instances = [
        {
          role_type = "MASTER"
        }
      ]
      block_storage_groups = [
        {
          role_type   = "OS"
          size_gb     = var.storage_size
          volume_type = var.storage_type
        }
      ]
    }
  ]

  maintenance_option = {
    use_maintenance_option = var.use_maintenance_option
    starting_day_of_week   = var.maintenance_start_day
    starting_time          = var.maintenance_start_time
    period_hour            = var.maintenance_period_hour
  }
}

# =============================================
# EPAS (Enterprise PostgreSQL Compatible) 생성
# =============================================
resource "samsungcloudplatformv2_epas_cluster" "main" {
  count = var.db_type == "epas" ? 1 : 0

  name                    = var.db_name
  dbaas_engine_version_id = var.epas_engine_version_id
  subnet_id               = var.subnet_id
  allowable_ip_addresses  = var.allowable_ip_addresses
  ha_enabled              = var.enable_ha
  nat_enabled             = var.enable_nat
  instance_name_prefix    = var.instance_name_prefix
  service_state           = var.service_state
  timezone                = var.db_timezone

  init_config_option = var.epas_init_config_option != null ? var.epas_init_config_option : local.epas_init_config_option
  instance_groups    = var.db_instance_groups != null ? var.db_instance_groups : local.db_instance_groups
  maintenance_option = var.maintenance_option != null ? var.maintenance_option : local.maintenance_option

  tags = merge(var.tags, {
    Name        = var.db_name
    environment = var.environment
    DBType      = "epas"
    managed-by  = "terraform"
  })

  lifecycle {
    # 프로덕션 DB 삭제 방지 (CLAUDE.md 보안 요구사항)
    # Terraform은 lifecycle 블록 내에서 변수/표현식을 사용할 수 없음 (설계 제한)
    #
    # [dev/staging 환경에서 DB 삭제가 필요한 경우]
    # 1. 이 값을 수동으로 false로 변경
    # 2. terraform destroy -target=module.database 실행
    # 3. 삭제 후 반드시 true로 복원
    prevent_destroy = true
  }
}

# =============================================
# Redis 캐시(Cachestore) 생성
# =============================================
resource "samsungcloudplatformv2_cachestore_cluster" "main" {
  count = var.db_type == "redis" ? 1 : 0

  name                    = var.db_name
  dbaas_engine_version_id = var.redis_engine_version_id
  subnet_id               = var.subnet_id
  allowable_ip_addresses  = var.allowable_ip_addresses
  ha_enabled              = var.enable_ha
  nat_enabled             = var.enable_nat
  instance_name_prefix    = var.instance_name_prefix
  service_state           = var.service_state
  timezone                = var.db_timezone
  replica_count           = var.redis_replica_count

  init_config_option = var.redis_init_config_option != null ? var.redis_init_config_option : local.redis_init_config_option
  instance_groups    = var.db_instance_groups != null ? var.db_instance_groups : local.redis_instance_groups
  maintenance_option = var.maintenance_option != null ? var.maintenance_option : local.maintenance_option

  tags = merge(var.tags, {
    Name        = var.db_name
    environment = var.environment
    DBType      = "redis"
    managed-by  = "terraform"
  })

  lifecycle {
    # 프로덕션 DB 삭제 방지 (CLAUDE.md 보안 요구사항)
    # Terraform은 lifecycle 블록 내에서 변수/표현식을 사용할 수 없음 (설계 제한)
    #
    # [dev/staging 환경에서 DB 삭제가 필요한 경우]
    # 1. 이 값을 수동으로 false로 변경
    # 2. terraform destroy -target=module.database 실행
    # 3. 삭제 후 반드시 true로 복원
    prevent_destroy = true
  }
}
