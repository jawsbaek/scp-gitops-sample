# 환경 공유 모듈 메인 설정
# 모든 환경(dev/staging/prod)의 공통 인프라를 정의합니다.
# 환경별 차이점은 변수로 주입받아 처리합니다.

terraform {
  required_version = ">= 1.11.0"
  required_providers {
    samsungcloudplatformv2 = {
      source  = "registry.terraform.io/SamsungSDSCloud/samsungcloudplatformv2"
      version = "3.1.7"
    }
    null = {
      source  = "hashicorp/null"
      version = ">= 3.0"
    }
  }
}

# =============================================
# 이름 기반 서브넷 룩업 (인덱스 버그 수정)
# =============================================
locals {
  # private_subnets 배열에서 이름 기반으로 서브넷 ID를 찾습니다.
  # 기존 인덱스 기반 참조([0], [2], [4])를 대체하여 서브넷 순서 변경에 안전합니다.
  subnet_ids_by_name = {
    for idx, s in var.private_subnets : s.name => module.vpc.private_subnet_ids[idx]
  }

  k8s_subnet_id   = local.subnet_ids_by_name[var.k8s_subnet_name]
  db_subnet_id    = local.subnet_ids_by_name[var.db_subnet_name]
  proxy_subnet_id = var.proxy_subnet_name != "" ? local.subnet_ids_by_name[var.proxy_subnet_name] : null

  # 멀티 AZ 노드 서브넷 ID 목록 (k8s_node_subnet_names가 비어있으면 k8s_subnet_id 하나만 사용)
  node_subnet_ids = length(var.k8s_node_subnet_names) > 0 ? [
    for name in var.k8s_node_subnet_names : local.subnet_ids_by_name[name]
  ] : [local.k8s_subnet_id]

  # squid_egress_ip_rules, squid_allowed_ips → locals_cidr.tf 참조

  # 사용자 CIDR × 포트(80/443) 조합 맵 — igw_user_lb for_each 용
  _user_lb_ports = var.create_firewall && var.user_lb_ip != "" && length(var.user_access_cidr) > 0 ? {
    for pair in setproduct(var.user_access_cidr, ["443", "80"]) :
    "${pair[0]}-${pair[1]}" => { cidr = pair[0], port = pair[1], proto = pair[1] == "443" ? "HTTPS" : "HTTP" }
  } : {}
}

# =============================================
# VPC 모듈 - 네트워크 인프라 구성
# =============================================
module "vpc" {
  source = "../vpc"

  vpc_name    = var.vpc_name
  vpc_cidr    = var.vpc_cidr
  environment = var.environment

  public_subnets  = var.public_subnets
  private_subnets = var.private_subnets

  enable_nat_gateway       = var.enable_nat_gateway
  enable_proxy_nat_gateway = var.enable_proxy_nat_gateway
  enable_internet_gateway  = true

  tags = var.common_tags
}

# =============================================
# 보안 그룹 - K8s 노드 (SKE 클러스터)
# =============================================
module "sg_k8s_nodes" {
  source = "../security"

  sg_name     = "${var.environment}-k8s-nodes-sg"
  environment = var.environment
  description = "${var.environment} 환경 SKE K8s 노드 보안 그룹"

  depends_on = [module.vpc]

  ingress_rules = [
    {
      description = "클러스터 내부 노드 간 통신 허용"
      protocol    = "ALL"
      from_port   = 0
      to_port     = 0
      cidr_blocks = [var.k8s_cidr]
    },
    {
      description = "Bastion-WAS에서 kubectl API 접속 허용"
      protocol    = "TCP"
      from_port   = 6443
      to_port     = 6443
      cidr_blocks = [var.public_cidr]
    },
    {
      description = "Bastion-WAS에서 HTTPS API 접속 허용"
      protocol    = "TCP"
      from_port   = 443
      to_port     = 443
      cidr_blocks = [var.public_cidr]
    },
    {
      description = "User LB에서 Istio HTTP 인그레스 허용"
      protocol    = "TCP"
      from_port   = 80
      to_port     = 80
      cidr_blocks = [var.public_cidr]
    },
    {
      description = "User LB에서 NodePort 서비스 허용"
      protocol    = "TCP"
      from_port   = 30000
      to_port     = 32767
      cidr_blocks = [var.public_cidr]
    }
  ]

  egress_rules = [
    {
      description = "EPAS DB 접속 허용"
      protocol    = "TCP"
      from_port   = 5444
      to_port     = 5444
      cidr_blocks = [var.db_cidr]
    },
    {
      description = "Redis 접속 허용"
      protocol    = "TCP"
      from_port   = 6379
      to_port     = 6379
      cidr_blocks = [var.db_cidr]
    },
    {
      description = "Squid LB 프록시 접속 허용 (외부 통신 경유)"
      protocol    = "TCP"
      from_port   = 43128
      to_port     = 43128
      cidr_blocks = [var.proxy_cidr]
    },
    {
      description = "클러스터 내부 노드 간 통신 허용"
      protocol    = "ALL"
      from_port   = 0
      to_port     = 0
      cidr_blocks = [var.k8s_cidr]
    },
    {
      description = "VPC 내부 DNS 조회 허용"
      protocol    = "UDP"
      from_port   = 53
      to_port     = 53
      cidr_blocks = [var.vpc_cidr]
    }
  ]

  tags = var.common_tags
}

# =============================================
# 보안 그룹 - DB (EPAS, Redis)
# =============================================
module "sg_db" {
  source = "../security"

  sg_name     = "${var.environment}-db-sg"
  environment = var.environment
  description = "${var.environment} 환경 데이터베이스 보안 그룹 (EPAS, Redis)"

  depends_on = [module.vpc]

  ingress_rules = [
    {
      description = "K8s 앱에서 EPAS 접속 허용"
      protocol    = "TCP"
      from_port   = 5444
      to_port     = 5444
      cidr_blocks = [var.k8s_cidr]
    },
    {
      description = "Bastion-DB에서 EPAS 관리 접속 허용"
      protocol    = "TCP"
      from_port   = 5444
      to_port     = 5444
      cidr_blocks = [var.public_cidr]
    },
    {
      description = "K8s 앱에서 Redis 접속 허용"
      protocol    = "TCP"
      from_port   = 6379
      to_port     = 6379
      cidr_blocks = [var.k8s_cidr]
    },
    {
      description = "Bastion-DB에서 Redis 관리 접속 허용"
      protocol    = "TCP"
      from_port   = 6379
      to_port     = 6379
      cidr_blocks = [var.public_cidr]
    }
  ]

  egress_rules = [
    {
      description = "패키지 업데이트용 Squid LB 프록시 접속 허용"
      protocol    = "TCP"
      from_port   = 43128
      to_port     = 43128
      cidr_blocks = [var.proxy_cidr]
    }
  ]

  tags = var.common_tags
}

# =============================================
# 보안 그룹 - Bastion-DB
# 운영자 -> Bastion-DB -> DB 서브넷
# =============================================
module "sg_bastion_db" {
  source = "../security"

  sg_name     = "${var.environment}-bastion-db-sg"
  environment = var.environment
  description = "${var.environment} 환경 Bastion-DB 보안 그룹 (DB 관리 전용)"

  depends_on = [module.vpc]

  ingress_rules = length(var.admin_cidr) > 0 ? [
    {
      description = "관리자 CIDR에서 SSH 허용"
      protocol    = "TCP"
      from_port   = 22
      to_port     = 22
      cidr_blocks = var.admin_cidr
    }
  ] : []

  egress_rules = [
    {
      description = "DB 서브넷으로 SSH 허용"
      protocol    = "TCP"
      from_port   = 22
      to_port     = 22
      cidr_blocks = [var.db_cidr]
    },
    {
      description = "DB 서브넷으로 EPAS 접속 허용"
      protocol    = "TCP"
      from_port   = 5444
      to_port     = 5444
      cidr_blocks = [var.db_cidr]
    },
    {
      description = "DB 서브넷으로 Redis 접속 허용"
      protocol    = "TCP"
      from_port   = 6379
      to_port     = 6379
      cidr_blocks = [var.db_cidr]
    },
    {
      description = "Squid LB 프록시 접속 허용"
      protocol    = "TCP"
      from_port   = 43128
      to_port     = 43128
      cidr_blocks = [var.proxy_cidr]
    }
  ]

  tags = var.common_tags
}

# =============================================
# 보안 그룹 - Bastion-WAS
# 운영자 -> Bastion-WAS -> K8s/Squid
# =============================================
module "sg_bastion_was" {
  source = "../security"

  sg_name     = "${var.environment}-bastion-was-sg"
  environment = var.environment
  description = "${var.environment} 환경 Bastion-WAS 보안 그룹 (K8s/VM 관리 전용)"

  depends_on = [module.vpc]

  ingress_rules = length(var.admin_cidr) > 0 ? [
    {
      description = "관리자 CIDR에서 SSH 허용"
      protocol    = "TCP"
      from_port   = 22
      to_port     = 22
      cidr_blocks = var.admin_cidr
    }
  ] : []

  egress_rules = [
    {
      description = "K8s 서브넷으로 SSH 허용"
      protocol    = "TCP"
      from_port   = 22
      to_port     = 22
      cidr_blocks = [var.k8s_cidr]
    },
    {
      description = "K8s API 서버(443) 접속 허용"
      protocol    = "TCP"
      from_port   = 443
      to_port     = 443
      cidr_blocks = [var.k8s_cidr]
    },
    {
      description = "K8s API 서버(6443) kubectl 접속 허용"
      protocol    = "TCP"
      from_port   = 6443
      to_port     = 6443
      cidr_blocks = [var.k8s_cidr]
    },
    {
      description = "퍼블릭 서브넷 내 Squid VM 관리 SSH 허용"
      protocol    = "TCP"
      from_port   = 22
      to_port     = 22
      cidr_blocks = [var.public_cidr]
    },
    {
      description = "Squid LB 프록시 접속 허용"
      protocol    = "TCP"
      from_port   = 43128
      to_port     = 43128
      cidr_blocks = [var.proxy_cidr]
    }
  ]

  tags = var.common_tags
}

# =============================================
# 보안 그룹 - Squid LB (프록시 로드 밸런서)
# =============================================
module "sg_squid_lb" {
  source = "../security"

  sg_name     = "${var.environment}-squid-lb-sg"
  environment = var.environment
  description = "${var.environment} 환경 Squid 내부 LB 보안 그룹"

  depends_on = [module.vpc]

  ingress_rules = [
    {
      description = "K8s 노드에서 프록시 요청 허용"
      protocol    = "TCP"
      from_port   = 43128
      to_port     = 43128
      cidr_blocks = [var.k8s_cidr]
    },
    {
      description = "DB VM에서 프록시 요청 허용"
      protocol    = "TCP"
      from_port   = 43128
      to_port     = 43128
      cidr_blocks = [var.db_cidr]
    },
    {
      description = "퍼블릭 서브넷(Bastion 등)에서 프록시 요청 허용"
      protocol    = "TCP"
      from_port   = 43128
      to_port     = 43128
      cidr_blocks = [var.public_cidr]
    }
  ]

  egress_rules = [
    {
      description = "퍼블릭 서브넷 Squid VM으로 프록시 트래픽 전달"
      protocol    = "TCP"
      from_port   = 43128
      to_port     = 43128
      cidr_blocks = [var.public_cidr]
    }
  ]

  tags = var.common_tags
}

# =============================================
# 보안 그룹 - User LB (사용자 대면 로드 밸런서)
# =============================================
module "sg_user_lb" {
  source = "../security"

  sg_name     = "${var.environment}-user-lb-sg"
  environment = var.environment
  description = "${var.environment} 환경 사용자 대면 LB 보안 그룹"

  depends_on = [module.vpc]

  ingress_rules = [
    {
      description = "사용자 CIDR에서 HTTPS 허용"
      protocol    = "TCP"
      from_port   = 443
      to_port     = 443
      cidr_blocks = var.user_access_cidr
    },
    {
      description = "사용자 CIDR에서 HTTP 허용"
      protocol    = "TCP"
      from_port   = 80
      to_port     = 80
      cidr_blocks = var.user_access_cidr
    }
  ]

  egress_rules = [
    {
      description = "K8s 노드로 HTTP 트래픽 전달"
      protocol    = "TCP"
      from_port   = 80
      to_port     = 80
      cidr_blocks = [var.k8s_cidr]
    },
    {
      description = "K8s 노드로 HTTPS 트래픽 전달"
      protocol    = "TCP"
      from_port   = 443
      to_port     = 443
      cidr_blocks = [var.k8s_cidr]
    },
    {
      description = "K8s 노드 NodePort 서비스로 트래픽 전달"
      protocol    = "TCP"
      from_port   = 30000
      to_port     = 32767
      cidr_blocks = [var.k8s_cidr]
    }
  ]

  tags = var.common_tags
}

# =============================================
# SKE 클러스터 모듈 - Kubernetes 클러스터
# =============================================
module "ske_cluster" {
  source = "../ske-cluster"

  cluster_name = var.cluster_name
  k8s_version  = var.k8s_version
  environment  = var.environment

  vpc_id                 = module.vpc.vpc_id
  subnet_id              = local.k8s_subnet_id
  security_group_id_list = [module.sg_k8s_nodes.security_group_id]
  cluster_volume_id      = var.cluster_volume_id

  node_pools           = var.node_pools
  default_keypair_name = var.default_keypair_name

  logging_enabled    = true
  monitoring_enabled = true

  tags = var.common_tags

  depends_on = [module.vpc, module.sg_k8s_nodes]
}

# =============================================
# 데이터베이스 모듈 - EPAS (애플리케이션 DB)
# =============================================
module "database_epas" {
  source = "../database"
  count  = var.enable_epas ? 1 : 0

  db_type           = "epas"
  db_name           = "${var.environment}-epas"
  db_spec           = var.db_spec
  storage_size      = var.db_storage_size
  storage_type      = "SSD"
  subnet_id         = local.db_subnet_id
  environment       = var.environment
  db_admin_password = var.db_admin_password

  enable_ha = var.enable_ha

  epas_engine_version_id = var.epas_engine_version_id
  backup_retention_days  = var.epas_backup_retention_days

  tags = var.common_tags

  depends_on = [module.vpc, module.sg_db]
}

# =============================================
# 데이터베이스 모듈 - Redis (캐시)
# =============================================
module "database_redis" {
  source = "../database"
  count  = var.enable_redis ? 1 : 0

  db_type           = "redis"
  db_name           = "${var.environment}-redis"
  db_spec           = var.redis_spec
  db_port           = 6379
  subnet_id         = local.db_subnet_id
  environment       = var.environment
  db_admin_password = var.db_admin_password

  redis_engine_version_id = var.redis_engine_version_id
  backup_retention_days   = var.redis_backup_retention_days

  tags = var.common_tags

  depends_on = [module.vpc, module.sg_db]
}

# =============================================
# 키페어 생성 (Bastion, Squid VM용)
# =============================================
module "keypair_bastion" {
  source = "../keypair"

  name        = coalesce(var.bastion_keypair_name, "${var.environment}-bastion-keypair")
  environment = var.environment
  tags        = var.common_tags
}

module "keypair_squid" {
  source = "../keypair"
  count  = var.squid_enabled ? 1 : 0

  name        = coalesce(var.squid_keypair_name, "${var.environment}-squid-keypair")
  environment = var.environment
  tags        = var.common_tags
}

# =============================================
# Bastion 모듈 - K8s/VM 관리용 (Bastion-WAS)
# =============================================
module "bastion_k8s_mgr" {
  source = "../bastion"

  environment      = var.environment
  bastion_type     = "k8s-mgr"
  bastion_spec     = var.bastion_spec
  public_subnet_id = module.vpc.public_subnet_ids[0]
  keypair_name     = module.keypair_bastion.name
  bastion_image_id = var.bastion_image_id
  admin_cidr       = var.admin_cidr
  tags             = var.common_tags

  egress_rules = [
    {
      description = "K8s 서브넷으로 SSH 허용"
      protocol    = "TCP"
      from_port   = 22
      to_port     = 22
      cidr        = var.k8s_cidr
    },
    {
      description = "K8s API 서버(443) 접속 허용"
      protocol    = "TCP"
      from_port   = 443
      to_port     = 443
      cidr        = var.k8s_cidr
    },
    {
      description = "K8s API 서버(6443) kubectl 접속 허용"
      protocol    = "TCP"
      from_port   = 6443
      to_port     = 6443
      cidr        = var.k8s_cidr
    },
    {
      description = "퍼블릭 서브넷 내 Squid VM 관리 SSH 허용"
      protocol    = "TCP"
      from_port   = 22
      to_port     = 22
      cidr        = var.public_cidr
    },
    {
      description = "Squid LB 프록시 접속 허용"
      protocol    = "TCP"
      from_port   = 43128
      to_port     = 43128
      cidr        = var.proxy_cidr
    }
  ]

  depends_on = [module.vpc, module.sg_bastion_was]
}

# =============================================
# Bastion 모듈 - DB 전용 (Bastion-DB)
# =============================================
module "bastion_db" {
  source = "../bastion"

  environment      = var.environment
  bastion_type     = "db"
  bastion_spec     = var.bastion_spec
  public_subnet_id = module.vpc.public_subnet_ids[0]
  keypair_name     = module.keypair_bastion.name
  bastion_image_id = var.bastion_image_id
  admin_cidr       = var.admin_cidr
  tags             = var.common_tags

  egress_rules = [
    {
      description = "DB 서브넷으로 SSH 허용"
      protocol    = "TCP"
      from_port   = 22
      to_port     = 22
      cidr        = var.db_cidr
    },
    {
      description = "DB 서브넷으로 EPAS 접속 허용"
      protocol    = "TCP"
      from_port   = 5444
      to_port     = 5444
      cidr        = var.db_cidr
    },
    {
      description = "DB 서브넷으로 Redis 접속 허용"
      protocol    = "TCP"
      from_port   = 6379
      to_port     = 6379
      cidr        = var.db_cidr
    },
    {
      description = "Squid LB 프록시 접속 허용"
      protocol    = "TCP"
      from_port   = 43128
      to_port     = 43128
      cidr        = var.proxy_cidr
    }
  ]

  depends_on = [module.vpc, module.sg_bastion_db]
}

# =============================================
# Squid Proxy 모듈 - 인터넷 프록시 서버
# 트래픽 흐름: K8s/DB -> Squid LB(proxy subnet) -> Squid VM -> Internet Gateway
# =============================================
module "squid_proxy" {
  source = "../squid-proxy"
  count  = var.squid_enabled ? 1 : 0

  environment      = var.environment
  public_subnet_id = module.vpc.public_subnet_ids[0]
  keypair_name     = var.squid_enabled ? module.keypair_squid[0].name : ""
  ubuntu_image_id  = var.ubuntu_image_id
  admin_cidr       = var.admin_cidr
  vpc_cidr         = var.vpc_cidr
  squid_spec       = var.squid_spec
  tags             = var.common_tags

  # Squid LB 서브넷(proxy subnet)에서만 43128 인바운드 허용
  allowed_cidrs = [var.proxy_cidr]

  # 아웃바운드: 삼성 정책 — 0.0.0.0/0 금지, IP/CIDR 명시 필수
  egress_ip_rules = local.squid_egress_ip_rules

  # Squid ACL IP 화이트리스트 (egress_ip_rules의 TCP CIDR 목록과 동기화)
  allowed_ips = local.squid_allowed_ips

  depends_on = [module.vpc]
}

# =============================================
# Squid Proxy 전용 로드 밸런서 (내부 LB)
# =============================================
module "load_balancer_squid" {
  source = "../load-balancer"
  count  = var.squid_enabled && var.proxy_subnet_name != "" ? 1 : 0

  lb_name     = "${var.environment}-squid-lb"
  vpc_id      = module.vpc.vpc_id
  subnet_id   = local.proxy_subnet_id
  environment = var.environment

  server_group_name     = "${var.environment}-squid-server-group"
  server_group_protocol = "TCP"
  lb_service_port       = 43128
  lb_service_protocol   = "TCP"

  server_members = [
    {
      server_id  = module.squid_proxy[0].vm_id
      ip_address = module.squid_proxy[0].private_ip
      port       = 43128
      weight     = 1
    }
  ]

  tags = var.common_tags

  depends_on = [module.vpc, module.squid_proxy, module.sg_squid_lb]
}

# =============================================
# 사용자 대면 로드 밸런서 (User LB)
# 사용자 -> User LB -> K8s Istio 인그레스
# =============================================
module "load_balancer_user" {
  source = "../load-balancer"
  count  = var.enable_user_lb ? 1 : 0

  lb_name     = "${var.environment}-user-lb"
  vpc_id      = module.vpc.vpc_id
  subnet_id   = module.vpc.public_subnet_ids[0] # LB frontend: 공인 서브넷
  environment = var.environment

  server_group_name     = "${var.environment}-user-server-group"
  server_group_protocol = "TCP"
  lb_service_port       = 443
  lb_service_protocol   = "TCP"

  # K8s 노드들을 백엔드로 등록 (Istio NodePort)
  server_members = []

  tags = var.common_tags

  depends_on = [module.vpc, module.ske_cluster, module.sg_user_lb]
}

# =============================================
# IGW 방화벽 규칙 - 관리자 SSH 인바운드
# SCP 정책: 0.0.0.0/0 금지 → 각 Bastion/Squid 공인 IP를 명시적으로 지정합니다.
# =============================================

# 관리자 CIDR → Bastion-K8s SSH
resource "samsungcloudplatformv2_firewall_firewall_rule" "igw_ssh_bastion_k8s" {
  for_each = var.create_firewall && length(var.admin_cidr) > 0 ? toset(var.admin_cidr) : toset([])

  firewall_id = module.vpc.igw_firewall_id

  firewall_rule_create = {
    direction           = "INBOUND"
    action              = "ALLOW"
    source_address      = [each.value]
    destination_address = [module.bastion_k8s_mgr.bastion_public_ip]
    status              = "ENABLE"
    description         = "관리자(${each.value}) → Bastion-K8s SSH 허용"
    service             = [{ service_type = "TCP", service_value = "22" }]
  }

  depends_on = [module.vpc, module.bastion_k8s_mgr]
}

# 관리자 CIDR → Bastion-DB SSH
# igw_ssh_bastion_k8s 완료 후 생성 (-parallelism=1 사용으로 순차 보장)
resource "samsungcloudplatformv2_firewall_firewall_rule" "igw_ssh_bastion_db" {
  for_each = var.create_firewall && length(var.admin_cidr) > 0 ? toset(var.admin_cidr) : toset([])

  firewall_id = module.vpc.igw_firewall_id

  firewall_rule_create = {
    direction           = "INBOUND"
    action              = "ALLOW"
    source_address      = [each.value]
    destination_address = [module.bastion_db.bastion_public_ip]
    status              = "ENABLE"
    description         = "관리자(${each.value}) → Bastion-DB SSH 허용"
    service             = [{ service_type = "TCP", service_value = "22" }]
  }

  depends_on = [module.vpc, module.bastion_db, samsungcloudplatformv2_firewall_firewall_rule.igw_ssh_bastion_k8s]
}

# 사용자 CIDR → User LB HTTP/HTTPS (사용자 트래픽 인바운드)
# user_lb_ip: LB 생성 후 콘솔에서 IP를 확인하여 tfvars에 입력하세요 (2단계 apply).
resource "samsungcloudplatformv2_firewall_firewall_rule" "igw_user_lb" {
  for_each = local._user_lb_ports

  firewall_id = module.vpc.igw_firewall_id

  firewall_rule_create = {
    direction           = "INBOUND"
    action              = "ALLOW"
    source_address      = [each.value.cidr]
    destination_address = [var.user_lb_ip]
    status              = "ENABLE"
    description         = "사용자(${each.value.cidr}) → User LB ${each.value.proto} 허용"
    service             = [{ service_type = "TCP", service_value = each.value.port }]
  }

  depends_on = [module.vpc]
}

# igw_egress_deny_all 제거:
# SCP 방화벽 정책상 source/destination 0.0.0.0/0 사용이 금지되어 있습니다.
# SCP IGW는 허용 규칙이 없는 트래픽을 기본 차단하므로 별도 deny-all 규칙 불필요합니다.
