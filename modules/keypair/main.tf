# 키페어 모듈 - SCP VM SSH 키페어 생성
terraform {
  required_version = ">= 1.11.0"
  required_providers {
    samsungcloudplatformv2 = {
      source = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
    }
  }
}

resource "samsungcloudplatformv2_virtualserver_keypair" "keypair" {
  name = var.name

  tags = merge(var.tags, {
    Name        = var.name
    environment = var.environment
    managed-by  = "terraform"
  })
}
