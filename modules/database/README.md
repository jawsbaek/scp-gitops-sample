# Database 모듈

SCP DBaaS를 사용하여 EPAS(Enterprise PostgreSQL) 또는 Redis(Cachestore) 클러스터를 생성합니다.
`db_type` 변수에 따라 해당 데이터베이스만 조건부로 생성됩니다.

---

## 생성 리소스

| SCP 리소스 | 생성 조건 | 설명 |
|-----------|----------|------|
| `samsungcloudplatformv2_epas_cluster` | `db_type = "epas"` | EPAS(PostgreSQL 호환) 클러스터 |
| `samsungcloudplatformv2_cachestore_cluster` | `db_type = "redis"` | Redis(Cachestore) 클러스터 |

두 리소스 모두 `lifecycle { prevent_destroy = true }`가 적용되어 있습니다.

---

## 입력 변수

### 필수 변수

| 변수명 | 타입 | 설명 |
|--------|------|------|
| `db_type` | `string` | 데이터베이스 종류 (`epas` 또는 `redis`) |
| `db_name` | `string` | 데이터베이스 인스턴스 이름 |
| `db_spec` | `string` | 인스턴스 사양 (예: `db1v2m4`, `db1v4m8`) |
| `subnet_id` | `string` | 데이터베이스가 배포될 서브넷 ID |
| `environment` | `string` | 배포 환경 (`dev`, `staging`, `prod`) |
| `db_admin_password` | `string` (sensitive) | DB 관리자 비밀번호 |

### 스토리지 설정

| 변수명 | 타입 | 기본값 | 설명 |
|--------|------|--------|------|
| `storage_size` | `number` | `100` | 스토리지 크기 (GB) |
| `storage_type` | `string` | `"SSD"` | 스토리지 타입 (`SSD`, `HDD`) |

### 접근 제어 및 네트워크

| 변수명 | 타입 | 기본값 | 설명 |
|--------|------|--------|------|
| `allowable_ip_addresses` | `list(string)` | `[]` | DB 접근 허용 IP 목록 |
| `enable_ha` | `bool` | `false` | HA 구성 활성화 (prod 권장) |
| `enable_nat` | `bool` | `false` | NAT 활성화 여부 |

### 공통 초기화 설정

| 변수명 | 타입 | 기본값 | 설명 |
|--------|------|--------|------|
| `db_port` | `number` | `5444` | DB 서비스 포트 (EPAS: 5444, Redis: 6379) |
| `db_admin_username` | `string` | `"admin"` | DB 관리자 계정 이름 |
| `db_encoding` | `string` | `"UTF-8"` | DB 인코딩 (EPAS 전용) |
| `db_locale` | `string` | `"C"` | DB 로케일 (EPAS 전용) |
| `db_timezone` | `string` | `"Asia/Seoul"` | DB 타임존 |
| `instance_name_prefix` | `string` | `"db"` | 인스턴스 이름 접두사 |
| `service_state` | `string` | `"RUNNING"` | DB 서비스 상태 |

### 엔진 버전

| 변수명 | 타입 | 기본값 | 설명 |
|--------|------|--------|------|
| `epas_engine_version_id` | `string` | `""` | EPAS 엔진 버전 ID |
| `redis_engine_version_id` | `string` | `""` | Redis 엔진 버전 ID |
| `epas_audit_enabled` | `bool` | `false` | EPAS Audit Log 활성화 |
| `redis_sentinel_port` | `number` | `26379` | Redis Sentinel 포트 |
| `redis_replica_count` | `number` | `1` | Redis 레플리카 수 |

### 백업 설정

| 변수명 | 타입 | 기본값 | 설명 |
|--------|------|--------|------|
| `backup_retention_days` | `number` | `7` | 백업 보존 기간 (일) |
| `backup_start_hour` | `number` | `2` | 백업 시작 시간 (시) |
| `backup_frequency_minute` | `number` | `1440` | 백업 주기 (분, 1440=매일) |

### 유지보수 설정

| 변수명 | 타입 | 기본값 | 설명 |
|--------|------|--------|------|
| `use_maintenance_option` | `bool` | `false` | 유지보수 옵션 사용 여부 |
| `maintenance_start_day` | `string` | `"SUN"` | 유지보수 시작 요일 |
| `maintenance_start_time` | `string` | `"0100"` | 유지보수 시작 시간 (SCP는 `0000` 불허) |
| `maintenance_period_hour` | `string` | `"1"` | 유지보수 기간 (시간) |

### 고급 설정 (직접 지정 시 기본값 덮어쓰기)

| 변수명 | 타입 | 기본값 | 설명 |
|--------|------|--------|------|
| `epas_init_config_option` | `any` | `null` | EPAS 초기화 설정 전체 Override |
| `redis_init_config_option` | `any` | `null` | Redis 초기화 설정 전체 Override |
| `db_instance_groups` | `any` | `null` | DB 인스턴스 그룹 설정 Override |
| `maintenance_option` | `any` | `null` | 유지보수 옵션 Override |

---

## 출력 값

| 출력명 | 타입 | 설명 |
|--------|------|------|
| `db_id` | `string` | 데이터베이스 인스턴스 ID |
| `db_endpoint` | `string` | 접속 엔드포인트 (Virtual IP, EPAS만 유효) |
| `db_port` | `number` | 접속 포트 |
| `db_type` | `string` | 데이터베이스 종류 |
| `db_name` | `string` | 인스턴스 이름 |
| `epas_id` | `string` | EPAS 인스턴스 ID (EPAS 타입만 유효) |
| `epas_virtual_ip` | `string` | EPAS Virtual IP |
| `redis_id` | `string` | Redis 인스턴스 ID (Redis 타입만 유효) |

---

## 사용 예시

### EPAS (애플리케이션 DB)

```hcl
module "database_epas" {
  source = "../modules/database"

  db_type           = "epas"
  db_name           = "dev-epas"
  db_spec           = "db1v2m4"
  storage_size      = 100
  storage_type      = "SSD"
  subnet_id         = module.vpc.private_subnet_ids[1]  # DB 서브넷
  environment       = "dev"
  db_admin_password = var.db_admin_password  # TF_VAR_db_admin_password로 주입

  enable_ha             = false  # prod에서는 true 권장
  db_port               = 5444
  backup_retention_days = 7

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }

  depends_on = [module.vpc]
}
```

### Redis (캐시)

```hcl
module "database_redis" {
  source = "../modules/database"

  db_type           = "redis"
  db_name           = "dev-redis"
  db_spec           = "db1v2m4"
  subnet_id         = module.vpc.private_subnet_ids[1]
  environment       = "dev"
  db_admin_password = var.db_admin_password
  db_port           = 6379

  backup_retention_days = 1

  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }
}
```

### HA 구성 (prod)

```hcl
module "database_epas" {
  source = "../modules/database"

  db_type    = "epas"
  db_name    = "prod-epas"
  db_spec    = "db1v4m8"
  enable_ha  = true  # ACTIVE_STANDBY 구성

  backup_retention_days   = 30
  use_maintenance_option  = true
  maintenance_start_day   = "SUN"
  maintenance_start_time  = "0200"
  maintenance_period_hour = "2"

  # ...
}
```

---

## 주의사항 및 제약사항

- **db_type**: `epas`와 `redis` 중 하나만 지정할 수 있습니다. 하나의 모듈 인스턴스로 하나의 DB만 생성됩니다.
- **db_port**: `db_type`에 맞는 포트를 명시하세요. EPAS=`5444`, Redis=`6379`. 기본값은 `5444`(EPAS 기준)이므로 Redis 사용 시 반드시 `6379`로 지정하세요.
- **db_spec 형식**: SCP DBaaS 서버 타입은 `db1v{cpu}m{mem}` 형식입니다. `db.m1.large` 형식은 허용되지 않습니다.
- **HA 구성**: `enable_ha = true` 시 EPAS는 `ACTIVE_STANDBY`, Redis는 `MASTER_REPLICA` 구성으로 생성됩니다.
- **비밀번호 보안**: `db_admin_password`는 `TF_VAR_db_admin_password` 환경변수로 주입하세요. `.tfvars`에 직접 기입하지 마세요.
- **유지보수 시간**: SCP는 `0000`(자정)을 유지보수 시작 시간으로 허용하지 않습니다. `0100` 이후 시간을 사용하세요.
- **prevent_destroy**: 모든 DB 리소스에 적용되어 있습니다. 삭제 전 반드시 `false`로 변경하고, 완료 후 복원하세요.
- **Redis endpoint**: SCP Cachestore는 현재 `virtual_ip_address`를 반환하지 않아 `db_endpoint`가 `null`입니다. 실제 접속 주소는 SCP 콘솔에서 확인하세요.
