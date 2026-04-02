<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# database/

## Purpose

SCP DBaaS 인스턴스(EPAS, Redis)를 프라이빗 서브넷에 생성합니다.
db_type 변수에 따라 필요한 데이터베이스만 조건부로 생성하며,
고가용성(HA) 구성, 백업 정책, 보안 그룹 연결을 자동화합니다.

## Key Files

| File | Description |
|------|-------------|
| `main.tf` | EPAS/Redis 인스턴스, instance_groups (HA), 보안 그룹 연결, 백업 설정 |
| `variables.tf` | db_type, db_spec (db1v/dbh2v 형식), admin 비밀번호, 백업 정책 등 |
| `outputs.tf` | 데이터베이스 엔드포인트, 포트, 유저명 출력 |

## Subdirectories

N/A

## For AI Agents

### Working In This Directory

- **DB 타입**: `epas` (PostgreSQL 호환) 또는 `redis` (캐시) 또는 둘 다 지원
- **HA 구성**: EPAS는 ACTIVE_STANDBY, Redis는 Sentinel 자동 구성
- **서버 스펙**: 표준 `db1v{cpu}m{mem}` 또는 대용량 `dbh2v{cpu}m{mem}` 형식
- **백업**: 시작 시간, 빈도(분), 보존 기간(일) 설정
- **비밀번호**: TF_VAR_db_admin_password 환경변수로 주입 (코드 하드코딩 금지)

### Common Patterns

```hcl
# DB 타입별 조건부 생성
db_type = "epas"  # "epas", "redis", "both"

# 서버 스펙
db_spec = "db1v4m8"  # 표준: db1v{cpu}m{mem}
# 또는
redis_spec = "dbh2v24m48"  # 대용량: dbh2v{cpu}m{mem}

# 백업 정책
backup_start_hour      = 23   # 23시(KST)
backup_frequency_minute = 60  # 1시간마다
backup_retention_days = 7    # 7일 보관

# 환경변수로 비밀번호 주입
TF_VAR_db_admin_password="<SecurePassword>"
```

## Dependencies

### Internal
- 자체 모듈 (다른 모듈에 의존하지 않음)

### External
- **Provider**: `samsungcloudplatformv2` v3.1.7
- **서브넷**: DB 프라이빗 서브넷 (environment 모듈에서 전달)
- **보안 그룹**: environment 모듈에서 생성한 DB SG (선택적)

## Security Notes

- **비밀번호**: 환경변수 전달만 사용, 코드 하드코딩 절대 금지
- **프라이빗 서브넷**: 퍼블릭 접근 차단, Bastion 또는 SKE 클러스터 내부에서만 접근
- **암호화**: SCP DBaaS는 전송 중 암호화 기본 지원
- **백업**: prod 환경은 최소 7일 이상 보관 권장
- **모니터링**: CloudWatch 또는 SCP 콘솔에서 성능 메트릭 모니터링

## DB 접근

- **EPAS**: psql 클라이언트로 접근 (Bastion 또는 SKE 노드에서)
- **Redis**: redis-cli로 접근 (포트 6379 또는 Sentinel)
