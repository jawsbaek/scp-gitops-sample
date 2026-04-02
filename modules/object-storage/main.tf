# Object Storage 모듈 - SCP Object Storage (S3 호환)
# 버킷 생성, 서버 사이드 암호화, 버저닝, 라이프사이클 정책을 구성합니다.

terraform {
  required_version = ">= 1.11.0"
  required_providers {
    samsungcloudplatformv2 = {
      source = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
    }
  }
}

# =============================================
# Object Storage 버킷 생성
# =============================================
resource "samsungcloudplatformv2_object_storage_bucket" "main" {
  bucket_name = var.bucket_name
  region      = var.region
  account_id  = var.account_id
  description = "${var.environment} 환경 Object Storage 버킷 - ${var.bucket_name}"

  # ----------------------
  # 서버 사이드 암호화 설정
  # ----------------------
  dynamic "server_side_encryption" {
    for_each = var.enable_encryption ? [1] : []
    content {
      algorithm = "AES256"
    }
  }

  # ----------------------
  # 버저닝 설정
  # 객체의 이전 버전을 유지하여 실수로 인한 삭제/덮어쓰기를 복구합니다.
  # ----------------------
  versioning {
    enabled = var.enable_versioning
  }

  # ----------------------
  # 라이프사이클 정책
  # 오래된 객체를 자동으로 삭제하여 스토리지 비용을 절감합니다.
  # ----------------------
  dynamic "lifecycle_rule" {
    for_each = var.lifecycle_rules
    content {
      prefix          = lifecycle_rule.value.prefix
      expiration_days = lifecycle_rule.value.expiration_days
      enabled         = true
    }
  }

  tags = merge(var.tags, {
    Name        = var.bucket_name
    environment = var.environment
    managed-by  = "terraform"
  })
}
