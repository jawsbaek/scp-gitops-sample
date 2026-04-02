# SCP OpenTofu 프로비저닝 이슈 로그

> dev 환경 최초 프로비저닝 과정에서 발생한 이슈 및 해결 방법을 기록합니다.
> SCP Provider v2(`samsungcloudplatformv2` v3.1.7) + OpenTofu 1.11.5 기준.

---

## 빠른 참조 인덱스

> 심각도: 🔴 Critical / 🟠 High / 🟡 Medium / 🟢 Low
> 상태: ✅ 해결됨 / ⚠️ 우회책 있음 / 🔄 진행중 / ❌ 미해결

| ID | 제목 | 심각도 | 상태 | 영향 모듈 |
|----|------|--------|------|-----------|
| [P-01](#p-01--scp-provider-account_id-설정-시-hmac-서명-실패-401) | account_id HMAC 충돌 (401) | 🔴 Critical | ✅ 해결됨 | providers.tf |
| [P-02](#p-02--vpc-서브넷-타입-public--private-미지원-400) | 서브넷 타입 PUBLIC/PRIVATE 미지원 (400) | 🟠 High | ✅ 해결됨 | modules/vpc |
| [P-03](#p-03--서브넷-이름-20자-초과-시-400-오류) | 서브넷 이름 20자 초과 (400) | 🟡 Medium | ✅ 해결됨 | dev.tfvars |
| [P-04](#p-04--igw-타입-public-미지원-400) | IGW 타입 PUBLIC 미지원 (400) | 🟠 High | ✅ 해결됨 | modules/vpc |
| [P-05](#p-05--igw-firewall_loggable--true-로그-스토리지-미설정-시-400) | IGW firewall_loggable=true 로그 미설정 (400) | 🟡 Medium | ✅ 해결됨 | modules/vpc |
| [P-06](#p-06--vpc당-서브넷-최대-3개-쿼터-초과-400) | VPC 서브넷 쿼터 초과 (400) | 🟠 High | ⚠️ 우회책 있음 | dev.tfvars |
| [P-07](#p-07--보안-그룹-loggable--true-설정-시-404-오류) | SG loggable=true → 404 | 🟠 High | ✅ 해결됨 | modules/security |
| [P-08](#p-08--sg-규칙-프로토콜-all-미지원-400) | SG 프로토콜 ALL 미지원 (400) | 🟠 High | ✅ 해결됨 | modules/security |
| [P-09](#p-09--db-유지보수-시작-시간-0시0000-미지원-400) | DB 유지보수 시간 0시(0000) 미지원 | 🟡 Medium | ✅ 해결됨 | modules/database |
| [P-10](#p-10--s3-백엔드-인증-실패--make-대신-tofu-직접-실행-시-401) | S3 백엔드 env var 미매핑 (401) | 🟠 High | ✅ 해결됨 | Makefile |
| [P-11](#p-11--scp-provider-업그레이드-316--317--lb-sdk-v12-만료-경고) | Provider 3.1.7 업그레이드 + LB SDK 만료 | 🟡 Medium | ✅ 해결됨 | 전체 모듈 |
| [P-12](#p-12--varproject_id--varaccount_id-리팩토링) | project_id → account_id 리팩토링 | 🟢 Low | ✅ 해결됨 | 전체 환경 |
| [P-13](#p-13--sg-모듈에-depends_on--modulevpc-누락--병렬-생성-레이스-컨디션) | SG depends_on vpc 누락 (레이스 컨디션) | 🔴 Critical | ✅ 해결됨 | modules/environment |
| [P-14](#p-14--provider-account_id-설정-시도--hmac-실패-404--401-전환) | Provider account_id → HMAC 실패 과정 | 🟢 Low | ✅ 해결됨 | providers.tf |
| [P-15](#p-15--squid-squid_enabled-초기-비활성화-후-재활성화) | Squid 일시 비활성화 후 재활성화 | 🟢 Low | ✅ 해결됨 | dev.tfvars |
| [P-16](#p-16--bastion--squid-vm-active-상태-미전환-미해결) | VM ACTIVE 미전환 (키페어/이미지) | 🔴 Critical | ✅ 해결됨 | modules/bastion |
| [P-17](#p-17--ske-클러스터-k8s-버전-v1280-미지원-404) | SKE K8s v1.28.0 미지원 (404) | 🟠 High | ✅ 해결됨 | modules/ske-cluster |
| [P-18](#p-18--db-백업-시작-시간-starting_time_hour-타입-오류-400) | DB backup_start_hour 타입 오류 (400) | 🟠 High | ✅ 해결됨 | modules/database |
| [P-19](#p-19--bastion--squid-vm-active-미전환--키페어이미지-id-미설정-빈-문자열) | VM ACTIVE 실패 — 이미지/키페어 미설정 | 🔴 Critical | ✅ 해결됨 | dev.tfvars |
| [P-20](#p-20--db-archive_frequency_minute--60--retention_period_day-400-오류) | DB archive_frequency_minute 60→1440 | 🟡 Medium | ✅ 해결됨 | modules/database |
| [P-21](#p-21--ske-k8s-v1335-미지원-가능성-404) | SKE v1.33.5 미지원 가능성 (404) | 🟠 High | 🔄 진행중 | modules/ske-cluster |
| [P-22](#p-22--ubuntu-이미지-data-source-필터-미매칭--vm-image_id---빈-문자열) | Ubuntu 이미지 data source 필터 미매칭 | 🔴 Critical | ✅ 해결됨 | environments/data.tf |
| [P-23](#p-23--키페어-409-conflict--scp-콘솔에-이미-존재-import-미지원) | 키페어 409 Conflict — import 미지원 | 🟠 High | ✅ 해결됨 | modules/keypair |
| [P-24](#p-24--epas-epas_engine_version_id----min_length-검증-오류) | EPAS engine_version_id="" — min_length 오류 | 🟠 High | 🔄 진행중 | modules/database |
| [P-25](#p-25--redis-retention_period_day-must-be-between-1-and-1--archive_frequency_minute-변경-후에도-지속) | Redis retention_period_day 범위 오류 지속 | 🟠 High | ❌ 미해결 | modules/database |
| [P-26](#p-26--ske-클러스터-404--cluster_volume_id--image_osimage_os_version-미설정) | SKE 404 — cluster_volume_id / image_os 미설정 | 🔴 Critical | ❌ 미해결 | modules/ske-cluster |
| [P-27](#p-27--bastionsquid-server-active-미전환--bastion_spec--s1large-유효성-미확인) | VM ACTIVE 실패 — spec 유효성 | 🟠 High | 🔄 진행중 | dev.tfvars |
| [P-28](#p-28--키페어-private_key-output-누락) | keypair private_key output 누락 | 🟡 Medium | ✅ 해결됨 | modules/keypair |
| [P-29](#p-29--make-명령-zsh-autoload-충돌) | make zsh autoload 충돌 | 🟢 Low | ✅ 해결됨 | 셸 환경 |
| [P-30](#p-30--scp-api-429-too-many-requests--squid-sg-규칙-병렬-refresh-과부하) | SCP API 429 — SG 병렬 refresh | 🟠 High | ✅ 해결됨 | 운영 절차 |
| [P-31](#p-31--bastion_keypair_name--squid_keypair_name-기본값-default-keypair--coalesce-오동작) | keypair 기본값 "default-keypair" → null | 🟡 Medium | ✅ 해결됨 | environments/variables.tf |
| [P-32](#p-32--scp-키페어-api-rename-미지원--in-place-update-불가) | SCP 키페어 rename API 미지원 | 🟡 Medium | ✅ 해결됨 | modules/keypair |
| [P-33](#p-33--state-stale-참조--scp에서-삭제된-키페어가-state에-잔존) | state stale 키페어 참조 (404) | 🟡 Medium | ✅ 해결됨 | state 관리 |
| [P-34](#p-34--bastionsquid-vm-invalid-server-state-state---근본-원인-미특정-진행-중) | VM boot_volume.size 8GB 배수 위반 | 🔴 Critical | ✅ 해결됨 | modules/bastion |
| [P-35](#p-35--vm-state--active-필드-누락--invalid-server-state-오류의-진짜-근본-원인) | VM state="ACTIVE" 필드 누락 | 🔴 Critical | ✅ 해결됨 | modules/bastion |
| [P-36](#p-36--lb-layer_type-필드-누락--invalid-value-for-layer-type--400) | LB layer_type 필드 누락 (400) | 🟠 High | ✅ 해결됨 | modules/load-balancer |
| [P-37](#p-37--lb-server-group-lb_method--vpc_id--subnet_id-누락-400) | LB Server Group 필드명 오류 (400) | 🟠 High | ✅ 해결됨 | modules/load-balancer |
| [P-38](#p-38--lb-listener-routing_action-필드-누락-400) | LB Listener routing_action 누락 (400) | 🟠 High | ✅ 해결됨 | modules/load-balancer |
| [P-39](#p-39--igw-방화벽-규칙-미생성--create_firewallfalse-기본값) | IGW 방화벽 규칙 미생성 (create_firewall=false) | 🟠 High | ✅ 해결됨 | modules/environment |
| [P-40](#p-40--igw-방화벽-규칙-400--destinationaddress--00000-금지) | IGW 방화벽 0.0.0.0/0 금지 (400) | 🟠 High | ✅ 해결됨 | modules/environment |
| [P-41](#p-41--user-lb-ip-terraform-미노출--https-인바운드-규칙-chicken-and-egg) | User LB IP Terraform 미노출 (chicken-and-egg) | 🟡 Medium | ⚠️ 우회책 있음 | environments/ |
| [P-42](#p-42--tofu-apply-429-too-many-requests--scp-api-레이트-리밋) | SCP API 429 — 병렬 refresh | 🟠 High | ✅ 해결됨 | 운영 절차 |
| [P-43](#p-43--user-lb-반복-error-상태--scp-lb-api-v12-deprecated) | User LB ERROR — SCP LB API v1.2 deprecated | 🔴 Critical | ⚠️ 우회책 있음 | modules/load-balancer |
| [P-44](#p-44--igw-egress-방화벽-규칙-400--scp-aws-ip-대역-거부) | IGW Egress 규칙 400 — AWS IP 대역 거부 | 🟠 High | ✅ 해결됨 | modules/environment |
| [P-45](#p-45--igw-방화벽-규칙-병렬-생성-400--deploying-상태-충돌) | IGW 방화벽 DEPLOYING 충돌 (병렬 생성 400) | 🟠 High | ✅ 해결됨 | modules/environment |
| [P-46](#p-46--igw-방화벽-exsmall-사이즈--최대-룰-5개-제한) | IGW 방화벽 exsmall — 룰 최대 5개 제한 | 🟡 Medium | ✅ 해결됨 | SCP 콘솔 |
| [P-47](#p-47--scp-api-429-too-many-requests--makefile-전체--parallelism3-기본화) | SCP API 429 — Makefile parallelism=3 기본화 | 🟠 High | ✅ 해결됨 | Makefile |
| [P-48](#p-48--itop-db-타입-오설정--pgsql5432--mysql3306-교정) | iTop DB 타입 오설정 (pgsql → mysql) | 🟡 Medium | ✅ 해결됨 | app-manifests/itop |

---

## FAQ — 자주 발생하는 이슈 TOP 7

> 처음 SCP 프로비저닝 시 가장 많이 마주치는 이슈를 요약합니다. 상세 내용은 각 이슈 링크를 참조하세요.

### FAQ-1 · API 401 — account_id 설정 금지 ([P-01](#p-01--scp-provider-account_id-설정-시-hmac-서명-실패-401), [P-14](#p-14--provider-account_id-설정-시도--hmac-실패-404--401-전환))

SCP Provider v2는 IAM 토큰 인증을 사용합니다. `providers.tf`에 `account_id`를 설정하면 HMAC 서명 방식으로 전환되어 모든 API 호출이 401로 실패합니다. `account_id`는 절대 설정하지 마세요.

### FAQ-2 · API 429 Too Many Requests — parallelism 제한 ([P-30](#p-30--scp-api-429-too-many-requests--squid-sg-규칙-병렬-refresh-과부하), [P-42](#p-42--tofu-apply-429-too-many-requests--scp-api-레이트-리밋), [P-47](#p-47--scp-api-429-too-many-requests--makefile-전체--parallelism3-기본화))

SCP API는 레이트 리밋이 엄격합니다. `tofu plan/apply` 시 항상 `-parallelism=3` 옵션을 사용하세요. Makefile을 통해 실행하면 자동 적용됩니다.

```bash
tofu apply -parallelism=3 -var-file=dev.tfvars -auto-approve
```

### FAQ-3 · VM "Invalid server state. State: " — 복합 원인 ([P-34](#p-34--bastionsquid-vm-invalid-server-state-state---근본-원인-미특정-진행-중), [P-35](#p-35--vm-state--active-필드-누락--invalid-server-state-오류의-진짜-근본-원인))

VM 생성 실패 시 두 가지를 동시에 확인하세요.
1. `state = "ACTIVE"` 필드가 리소스에 명시되어 있는가
2. `boot_volume.size`가 8GB 배수인가 (최솟값 16GB)

### FAQ-4 · loggable=true → 404/400 — 로그 스토리지 미설정 환경 ([P-05](#p-05--igw-firewall_loggable--true-로그-스토리지-미설정-시-400), [P-07](#p-07--보안-그룹-loggable--true-설정-시-404-오류))

IGW 및 보안 그룹의 `loggable = true`는 SCP 로그 스토리지가 사전에 연결되어 있어야 합니다. 로그 스토리지 미구성 환경에서는 반드시 `loggable = false`로 설정하세요.

### FAQ-5 · 키페어 충돌 및 관리 ([P-23](#p-23--키페어-409-conflict--scp-콘솔에-이미-존재-import-미지원), [P-32](#p-32--scp-키페어-api-rename-미지원--in-place-update-불가), [P-33](#p-33--state-stale-참조--scp에서-삭제된-키페어가-state에-잔존))

SCP 키페어는 `import` 및 `rename`이 미지원됩니다. 409 Conflict 발생 시 SCP 콘솔에서 직접 삭제 후 `tofu apply`로 재생성하세요. state와 실제 리소스 불일치 시 `tofu state rm`으로 stale 항목을 제거하세요.

### FAQ-6 · SCP API 허용값 — 흔히 틀리는 설정값 ([P-02](#p-02--vpc-서브넷-타입-public--private-미지원-400), [P-04](#p-04--igw-타입-public-미지원-400), [P-08](#p-08--sg-규칙-프로토콜-all-미지원-400))

| 리소스 | 잘못된 값 | 올바른 값 |
|--------|-----------|-----------|
| 서브넷 type | `PUBLIC`, `PRIVATE` | `GENERAL` |
| IGW type | `PUBLIC` | `IGW` |
| SG 프로토콜 | `ALL` (대문자) | `null` (모두 허용) / `tcp`, `udp`, `icmp` (소문자) |
| IGW 방화벽 | `source/destination = 0.0.0.0/0` | 구체적 CIDR 명시 |

### FAQ-7 · IGW 방화벽 규칙 생성 순서 — DEPLOYING 충돌 ([P-45](#p-45--igw-방화벽-규칙-병렬-생성-400--deploying-상태-충돌), [P-46](#p-46--igw-방화벽-exsmall-사이즈--최대-룰-5개-제한))

IGW 방화벽 규칙은 병렬 생성 시 DEPLOYING 상태 충돌로 400이 발생합니다. `depends_on`으로 순서를 강제하고, `-parallelism=1`을 사용하세요. 또한 기본 방화벽 사이즈(exsmall)는 룰 5개로 제한되므로 SCP 콘솔에서 small 이상으로 업그레이드가 필요합니다.

---

## 이슈 목록

### P-01 · SCP Provider account_id 설정 시 HMAC 서명 실패 (401)

| 항목 | 내용 |
|------|------|
| **심각도** | 🔴 Critical |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `provider "samsungcloudplatformv2"` 블록에 `account_id` 설정 시 모든 API 호출에서 401 반환 |
| **원인** | SCP Provider v2는 IAM 토큰 기반 인증을 사용하며, `account_id`를 설정하면 HMAC 서명 방식으로 전환되어 충돌 발생 |
| **해결** | `providers.tf`에서 `account_id` 줄을 주석 처리 |
| **파일** | `environments/providers.tf` |

```hcl
provider "samsungcloudplatformv2" {
  auth_url       = "https://iam.example-cloud.com/v1"
  default_region = var.region
  # account_id = var.account_id  # HMAC 서명 실패 유발 — 주석 필수
}
```

---

### P-02 · VPC 서브넷 타입 "PUBLIC" / "PRIVATE" 미지원 (400)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `samsungcloudplatformv2_vpc_subnet` 생성 시 400 오류 |
| **원인** | SCP Provider v2의 서브넷 타입 허용값은 `GENERAL`, `LOCAL`, `VPC_ENDPOINT`만 해당. `PUBLIC`/`PRIVATE`는 미지원 |
| **해결** | 퍼블릭·프라이빗 서브넷 모두 타입을 `GENERAL`로 변경 |
| **파일** | `modules/vpc/main.tf` |

```hcl
# 변경 전
type = "PUBLIC"   # → 400
type = "PRIVATE"  # → 400

# 변경 후
type = "GENERAL"
```

---

### P-03 · 서브넷 이름 20자 초과 시 400 오류

| 항목 | 내용 |
|------|------|
| **심각도** | 🟡 Medium |
| **해결 상태** | ✅ 해결됨 |
| **증상** | 서브넷 이름이 20자를 초과하면 SCP API에서 400 반환 |
| **원인** | SCP Object 이름 최대 길이 제한 (20자) |
| **해결** | `dev.tfvars`에서 서브넷 이름 단축 |
| **파일** | `environments/dev.tfvars` |

```
dev-private-k8s-subnet (22자) → dev-k8s-subnet (14자)  ✅
dev-private-db-subnet  (21자) → dev-db-subnet  (13자)  ✅
```

---

### P-04 · IGW 타입 "PUBLIC" 미지원 (400)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `samsungcloudplatformv2_vpc_internet_gateway` 생성 시 400 |
| **원인** | SCP IGW 타입 허용값: `IGW`, `GGW`, `SIGW`. `PUBLIC`은 미지원 |
| **해결** | 기본값을 `"IGW"`로 변경 |
| **파일** | `modules/vpc/variables.tf` |

```hcl
variable "internet_gateway_type" {
  default = "IGW"   # 이전: "PUBLIC"
}
```

---

### P-05 · IGW `firewall_loggable = true` 로그 스토리지 미설정 시 400

| 항목 | 내용 |
|------|------|
| **심각도** | 🟡 Medium |
| **해결 상태** | ✅ 해결됨 |
| **증상** | IGW 생성 시 "로그 스토리지가 설정되지 않았습니다" 400 오류 |
| **원인** | `firewall_loggable = true`는 SCP 로그 스토리지 연결이 사전에 필요 |
| **해결** | `firewall_loggable = false`로 설정 (로그 스토리지 미구성 환경) |
| **파일** | `modules/vpc/main.tf` |

---

### P-06 · VPC당 서브넷 최대 3개 쿼터 초과 (400)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ⚠️ 우회책 있음 |
| **증상** | 4번째 서브넷 생성 시 쿼터 초과로 400 오류 |
| **원인** | SCP VPC당 `GENERAL`/`LOCAL` 서브넷 최대 3개 제한 (dev 환경) |
| **해결** | Proxy 전용 서브넷(4번째) 제거. Squid VM을 퍼블릭 서브넷에 직접 배치 (Option 2 선택) |
| **파일** | `environments/dev.tfvars` |
| **비고** | staging/prod 환경에서 쿼터 증설 요청 필요 시 SCP 관리자에게 문의 |

```hcl
# 제거된 항목
# proxy_subnet_name = "dev-proxy-subnet"

# 대체 설정
proxy_cidr    = "10.10.0.0/16"   # VPC CIDR 전체 (Squid 직접 접근)
squid_enabled = true              # Squid VM은 public subnet에 배치
```

---

### P-07 · 보안 그룹 `loggable = true` 설정 시 404 오류

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | SG 생성 API 호출 시 404 반환 |
| **원인** | `loggable = true`는 로그 스토리지 리소스가 사전에 존재해야 함. 미설정 환경에서 내부 참조 실패로 404 발생 |
| **해결** | 모든 SG 모듈의 `loggable` 기본값을 `false`로 변경 |
| **파일** | `modules/security/variables.tf`, `modules/bastion/main.tf`, `modules/squid-proxy/main.tf` |

```hcl
variable "loggable" {
  default = false   # 이전: true
}
```

---

### P-08 · SG 규칙 프로토콜 "ALL" 미지원 (400)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `samsungcloudplatformv2_security_group_security_group_rule` 생성 시 "지원하지 않는 프로토콜" 400 오류 |
| **원인** | SCP SG 규칙 허용 프로토콜: `null`(모두), `tcp`, `udp`, `icmp` — 소문자만 허용. `ALL` 및 대문자 미지원 |
| **해결** | `"ALL"` → `null`, 나머지는 `lower()` 변환 |
| **파일** | `modules/security/main.tf` |

```hcl
protocol       = each.value.protocol == "ALL" ? null : lower(each.value.protocol)
port_range_min = each.value.protocol == "ALL" ? null : (each.value.from_port == 0 ? null : each.value.from_port)
port_range_max = each.value.protocol == "ALL" ? null : (each.value.to_port == 0 ? null : each.value.to_port)
```

---

### P-09 · DB 유지보수 시작 시간 0시(0000) 미지원 (400)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟡 Medium |
| **해결 상태** | ✅ 해결됨 |
| **증상** | DB 생성 시 "starting_time_hour는 0을 허용하지 않습니다" 400 오류 |
| **원인** | SCP DB 유지보수 윈도우의 `starting_time_hour`에 `0`(자정) 값 미지원 |
| **해결** | 기본값을 `"0000"` → `"0100"`으로 변경 |
| **파일** | `modules/database/variables.tf` |

```hcl
variable "maintenance_start_time" {
  default = "0100"   # 이전: "0000" (자정은 SCP 미지원)
}
```

---

### P-10 · S3 백엔드 인증 실패 — `make` 대신 `tofu` 직접 실행 시 (401)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `tofu plan -var-file=dev.tfvars` 직접 실행 시 S3 백엔드 401 오류 |
| **원인** | Makefile이 `SCP_TF_ACCESS_KEY` → `AWS_ACCESS_KEY_ID` 매핑을 자동 처리하지만, `tofu` 직접 실행 시 이 매핑이 적용되지 않음 |
| **해결** | 항상 `make plan/apply/init ENV=dev` 명령 사용. 또는 직접 실행 전 환경변수 수동 export |
| **주의** | `~/.zshrc`에는 `SCP_TF_ACCESS_KEY`/`SCP_TF_SECRET_KEY`만 설정. `AWS_*` 변수는 Makefile이 실행 시 동적 주입 |

```bash
# 올바른 사용법
make plan ENV=dev
make apply ENV=dev

# tofu 직접 실행이 필요한 경우
export AWS_ACCESS_KEY_ID=$SCP_TF_ACCESS_KEY
export AWS_SECRET_ACCESS_KEY=$SCP_TF_SECRET_KEY
tofu plan -var-file=dev.tfvars -out=dev.tfplan
```

---

### P-11 · SCP Provider 업그레이드 (3.1.6 → 3.1.7) + LB SDK v1.2 만료 경고

| 항목 | 내용 |
|------|------|
| **심각도** | 🟡 Medium |
| **해결 상태** | ✅ 해결됨 |
| **내용** | SCP Provider 버전 3.1.6 → 3.1.7 업그레이드 (전체 12개 모듈) |
| **경고** | SCP LB SDK v1.2는 **2026-03-31** 만료 예정. LB SDK v2 업그레이드 필요 |
| **파일** | 전체 `modules/*/main.tf` (12개), `docs/security-requirements/supply-chain/terraform-provider-policy.md` |

---

### P-12 · `var.project_id` → `var.account_id` 리팩토링

| 항목 | 내용 |
|------|------|
| **심각도** | 🟢 Low |
| **해결 상태** | ✅ 해결됨 |
| **내용** | SCP 프로젝트 식별자 변수명 통일 (`project_id` → `account_id`) |
| **값** | `efc6f4e5c9a14c209c678f000527e7c4` |
| **파일** | `environments/variables.tf`, `environments/main.tf`, `modules/environment/variables.tf`, `modules/object-storage/variables.tf`, `modules/object-storage/main.tf`, `environments/dev.tfvars` |

---

### P-13 · SG 모듈에 `depends_on = [module.vpc]` 누락 — 병렬 생성 레이스 컨디션

| 항목 | 내용 |
|------|------|
| **심각도** | 🔴 Critical |
| **해결 상태** | ✅ 해결됨 |
| **증상** | VPC 생성 직후 SG가 병렬로 시작되며 실패 (400/404) |
| **원인** | `environments/main.tf`에서 SG 모듈 6개에 `depends_on = [module.vpc]`가 없어, VPC 완료 전 SG 생성 시도 |
| **해결** | 모든 SG 모듈 호출 블록에 `depends_on = [module.vpc]` 추가 |
| **파일** | `modules/environment/main.tf` (sg_k8s_nodes, sg_db, sg_bastion_db, sg_bastion_was, sg_squid_lb, sg_user_lb 6개) |

```hcl
module "sg_k8s_nodes" {
  source = "../../modules/security"
  # ... 변수들 ...
  depends_on = [module.vpc]   # 추가
}
```

---

### P-14 · Provider `account_id` 설정 시도 → HMAC 실패 (404 → 401 전환)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟢 Low |
| **해결 상태** | ✅ 해결됨 |
| **증상** | SG 404 오류 해결을 위해 `providers.tf`에 `account_id` 추가 시도 → 모든 API 호출 401로 전환 |
| **원인** | SCP API는 IAM 토큰 방식인데, `account_id` 설정 시 Provider 내부에서 HMAC 서명 방식으로 전환됨 |
| **과정** | SG 404 → 서비스 미활성화 오판 → account_id 추가 시도 → 401 HMAC 실패 → account_id 제거 → SG 404 원인은 loggable=true임을 후속 확인 |
| **교훈** | SCP Provider v2에서 `account_id`는 절대 설정 금지. SG 404는 `loggable` 설정 문제였음 (P-07 참조) |
| **파일** | `environments/providers.tf` |

---

### P-15 · Squid `squid_enabled` 초기 비활성화 후 재활성화

| 항목 | 내용 |
|------|------|
| **심각도** | 🟢 Low |
| **해결 상태** | ✅ 해결됨 |
| **내용** | 서브넷 쿼터(P-06) 해결 당시 Squid를 일시적으로 `squid_enabled = false`로 비활성화하여 apply 진행. 이후 Option 2(Squid를 public subnet에 직접 배치) 확정 후 `squid_enabled = true`로 재활성화 |
| **리소스 수 변화** | 151 → 90 (Squid 비활성화) → 141 (Squid 재활성화, VPC 이미 생성됨) |
| **파일** | `environments/dev.tfvars` |

---

### P-16 · Bastion / Squid VM ACTIVE 상태 미전환 (미해결)

| 항목 | 내용 |
|------|------|
| **심각도** | 🔴 Critical |
| **해결 상태** | ✅ 해결됨 |
| **증상** | VM 생성 후 ACTIVE 상태에 도달하지 못하고 오류 발생 |
| **추정 원인** | ① 키페어 `default-keypair` 미존재, 또는 ② Ubuntu 이미지 ID `b8cd519a-c8ce-4a51-ac8d-aab9888339bc` 무효 |
| **확인 사항** | SCP 콘솔에서 키페어 이름 및 Ubuntu 24.04 이미지 ID 직접 확인 필요 |
| **상태** | **진행 중** — SCP 콘솔 확인 후 `dev.tfvars`의 `keypair_name`, `bastion_image_id` 값 수정 예정 |

---

### P-17 · SKE 클러스터 K8s 버전 v1.28.0 미지원 (404)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `Error Creating Cluster: Could not create cluster, unexpected error: 404 Not Found. Reason: No KubernetesVersion found: v1.28.0` |
| **원인** | SCP에서 Kubernetes v1.28.0 버전을 더 이상 지원하지 않음 |
| **해결** | `k8s_version` 기본값 변경: `"1.28"` → `"1.33.5"` (사용자 요청). `environments/dev.tfvars`에 명시적 설정 추가 |
| **파일** | `modules/ske-cluster/variables.tf`, `environments/dev.tfvars` |

---

### P-18 · DB 백업 시작 시간 `starting_time_hour` 타입 오류 (400)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | EPAS 및 Redis 클러스터 생성 시 `400 Bad Request: starting_time_hour must not be start 0` |
| **원인** | `backup_start_hour` 변수가 `type = string`, `default = "02"`로 선언됨. SCP API가 문자열 `"02"`를 정수 `0`으로 파싱하거나, 선행 0(leading zero)을 허용하지 않음 |
| **해결** | `backup_start_hour` → `type = number`, `default = 2`. `backup_frequency_minute` → `type = number`, `default = 60` |
| **파일** | `modules/database/variables.tf` |

---

### P-19 · Bastion / Squid VM ACTIVE 미전환 — 키페어·이미지 ID 미설정 (빈 문자열)

| 항목 | 내용 |
|------|------|
| **심각도** | 🔴 Critical |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `Error Creating Server: Invalid server state. Server state must be 'ACTIVE' during creation. State: ` (상태값 빈 문자열) |
| **원인** | `bastion_image_id`, `ubuntu_image_id`의 기본값이 `""` (빈 문자열). SCP VM 생성 시 유효한 이미지 ID 필수. `bastion_keypair_name`, `squid_keypair_name`도 미설정 가능성 |
| **해결** | SCP 콘솔에서 Ubuntu 24.04 이미지 ID 및 키페어 이름 확인 후 `environments/dev.tfvars`에 명시 |
| **상태** | **진행 중** — SCP 콘솔 확인 필요 |
| **파일** | `environments/dev.tfvars` |

---

## 요약 테이블

| # | 이슈 | 영향 모듈 | 상태 |
|---|------|-----------|------|
| P-01 | account_id HMAC 충돌 | providers.tf | ✅ 해결 |
| P-02 | 서브넷 타입 GENERAL로 변경 | modules/vpc | ✅ 해결 |
| P-03 | 서브넷 이름 20자 초과 | dev.tfvars | ✅ 해결 |
| P-04 | IGW 타입 IGW로 변경 | modules/vpc | ✅ 해결 |
| P-05 | IGW loggable=false | modules/vpc | ✅ 해결 |
| P-06 | 서브넷 쿼터 초과 (4→3개) | dev.tfvars | ✅ 해결 (proxy 서브넷 제거) |
| P-07 | SG loggable=false | modules/security, bastion, squid-proxy | ✅ 해결 |
| P-08 | SG 프로토콜 ALL→null | modules/security | ✅ 해결 |
| P-09 | DB 유지보수 시간 0→0100 | modules/database | ✅ 해결 |
| P-10 | S3 백엔드 env var 미매핑 | Makefile 사용 습관 | ✅ 해결 (make 명령 사용) |
| P-11 | Provider 3.1.7 업그레이드 | 전체 모듈 | ✅ 완료 |
| P-12 | project_id → account_id 리팩토링 | 전체 환경 | ✅ 완료 |
| P-13 | SG depends_on vpc 누락 (레이스 컨디션) | modules/environment | ✅ 해결 |
| P-14 | Provider account_id → HMAC 실패 시도 과정 기록 | providers.tf | ✅ 해결 |
| P-15 | Squid squid_enabled 초기 비활성화 후 재활성화 | dev.tfvars | ✅ 완료 |
| P-16 | VM ACTIVE 미전환 (키페어/이미지) | modules/bastion, squid-proxy | ✅ 해결 (P-22~P-23으로 분리) |
| P-17 | SKE K8s v1.28.0 미지원 → 1.33.5로 변경 | modules/ske-cluster | ✅ 해결 |
| P-18 | DB backup_start_hour string→number 타입 변경 | modules/database | ✅ 해결 |
| P-19 | VM ACTIVE 실패 — 이미지/키페어 미설정 | environments/dev.tfvars | ✅ 해결 (P-22~P-23으로 분리) |
| P-20 | DB archive_frequency_minute 60→1440 | modules/database | ✅ 해결 |
| P-21 | SKE v1.33.5 미지원 가능성 | modules/ske-cluster | 🔄 진행 중 |
| P-22 | Ubuntu 이미지 data source 필터 미매칭 | environments/data.tf | ✅ 해결 |
| P-23 | 키페어 409 Conflict — import 미지원 | modules/keypair | ✅ 해결 (tofu destroy -target + apply -target으로 재생성) |
| P-24 | EPAS engine_version_id="" — min_length 오류 | modules/database, environments/data.tf | 🔄 진행 중 (data source 추가 완료) |
| P-25 | Redis retention_period_day 범위 오류 지속 | modules/database | ❌ 미해결 — cachestore engine version 스키마 필요 |
| P-26 | SKE 404 — cluster_volume_id / image_os 미설정 | environments/dev.tfvars | ❌ 미해결 — 콘솔 확인 필요 |
| P-27 | Bastion/Squid Server ACTIVE 실패 — spec 유효성 | environments/dev.tfvars | 🔄 진행 중 — P-23 해결 후 재시도 |
| P-28 | keypair private_key output 누락 | modules/keypair, modules/environment | ✅ 해결 |
| P-29 | make zsh autoload 충돌 | 셸 환경 | ✅ 해결 (/usr/bin/make 또는 직접 tofu 실행) |
| P-30 | SCP API 429 rate limit (Squid SG 50개+ refresh) | 운영 절차 | ✅ 해결 (-refresh=false 사용) |
| P-31 | keypair 기본값 "default-keypair" → null 변경 필요 | environments/variables.tf, modules/environment/variables.tf | ✅ 해결 |
| P-32 | SCP keypair rename API 미지원 | modules/keypair | ✅ 해결 (destroy + create 패턴) |
| P-33 | state stale keypair 참조 — 404 오류 | state 관리 | ✅ 해결 (tofu state rm) |
| P-34 | Bastion/Squid VM ACTIVE 미전환 — boot_volume.size 8GB 배수 아님 (최솟값 16GB) | modules/bastion, squid-proxy | ✅ 해결 (16으로 수정) |
| P-35 | VM `state = "ACTIVE"` 필드 누락 — "Invalid server state" 진짜 원인 | modules/bastion, squid-proxy | ✅ 해결 |
| P-36 | LB `layer_type` 누락 → "Invalid value for layer type: " | modules/load-balancer | ✅ 해결 |
| P-37 | LB Server Group `lb_method`/`vpc_id`/`subnet_id` 필드명 오류 | modules/load-balancer | ✅ 해결 |
| P-38 | LB Listener `routing_action` 누락 → "Input should be 'LB_SERVER_GROUP'" | modules/load-balancer | ✅ 해결 |
| P-39 | IGW 방화벽 규칙 미생성 (`create_firewall=false`) + egress deny-all 오설계 | environments/, modules/environment | ✅ 해결 |
| P-40 | IGW 방화벽 규칙 `0.0.0.0/0` 금지 → 구체적 공인 IP 지정 | modules/environment | ✅ 해결 |
| P-41 | User LB IP Terraform 미노출 — chicken-and-egg | environments/ | ✅ 해결 |
| P-42 | SCP API 429 rate limit (병렬 refresh) | 운영 절차 | ✅ 해결 |
| P-43 | User LB ERROR 상태 — SCP LB API v1.2 deprecated | modules/load-balancer, environments/ | ✅ 해결 (enable_user_lb=false) |
| P-44 | IGW Egress 규칙 400 — AWS IP 대역 / UDP 거부 | modules/environment | ✅ 해결 (egress 비활성화) |
| P-45 | IGW 방화벽 DEPLOYING 충돌 — 병렬 룰 생성 400 | modules/environment | ✅ 해결 (-parallelism=1) |
| P-46 | IGW 방화벽 exsmall 사이즈 — 룰 최대 5개 제한 | SCP 콘솔 | ✅ 해결 (콘솔 업그레이드) |
| P-47 | SCP API 429 — Makefile 전체 `-parallelism=3` 기본화 | Makefile | ✅ 해결 |
| P-48 | iTop DB 타입 오설정 — pgsql(5432) → mysql(3306) 교정 | app-manifests/itop | ✅ 해결 |

### P-20 · DB `archive_frequency_minute = 60` → `retention_period_day` 400 오류

| 항목 | 내용 |
|------|------|
| **심각도** | 🟡 Medium |
| **해결 상태** | ✅ 해결됨 |
| **증상** | EPAS: `retention_period_day must be between 3 and 3`, Redis: `retention_period_day must be between 1 and 1` |
| **원인** | `archive_frequency_minute = 60` (매시간) 설정이 SCP DBaaS 정책과 충돌. 일간 백업(`1440`분)이어야 retention_period_day 검증 통과 |
| **해결** | `backup_frequency_minute` 기본값 `60` → `1440` (일 1회 백업) |
| **파일** | `modules/database/variables.tf` |

---

### P-21 · SKE K8s v1.33.5 미지원 가능성 (404)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | 🔄 진행중 |
| **증상** | `Error Creating Cluster: 404 Not Found. Reason: The requested resource could not be found.` |
| **원인** | SCP SKE에서 v1.33.5를 아직 지원하지 않을 가능성 |
| **해결** | SCP 콘솔 > SKE > 클러스터 생성에서 지원 버전 확인 후 `dev.tfvars` `k8s_version` 수정 필요 |
| **상태** | **진행 중** — SCP 콘솔 확인 필요 |

---

### P-22 · Ubuntu 이미지 Data Source 필터 미매칭 — VM image_id = "" (빈 문자열)

| 항목 | 내용 |
|------|------|
| **심각도** | 🔴 Critical |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `Error Creating Server: Invalid server state. State: ` (빈 문자열) — Bastion 2개, Squid 1개 |
| **원인** | `data.tf`의 `samsungcloudplatformv2_virtualserver_images` 필터 (`os_distro=ubuntu`, `status=ACTIVE`, `visibility=public`)가 SCP 이미지 목록에서 매칭되는 결과 없음 → `ids` 빈 목록 → image_id = "" |
| **해결** | `status`, `visibility` 필터 제거 후 `os_distro + name regex`만으로 재시도 → `65d2d2c7-f156-4543-9e68-39ed9741e069` 조회 성공 |
| **상태** | ✅ 해결 |
| **파일** | `environments/data.tf`, `environments/main.tf` |

---

### P-23 · 키페어 409 Conflict — SCP 콘솔에 이미 존재, import 미지원

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `Error creating keypair: 409 Conflict` — `dev-squid-keypair`, `dev-bastion-keypair` 이미 SCP에 존재 |
| **원인** | 이전 수동 생성 또는 실패한 apply 잔재. `samsungcloudplatformv2_virtualserver_keypair`는 `terraform import` 미지원 (private_key를 재조회할 수 없음) |
| **해결 방법** | SCP 콘솔 > Compute > Key Pairs에서 해당 키페어 **직접 삭제** 후 `tofu apply` 재실행 (Terraform이 새로 생성하며 private_key output 제공) |
| **상태** | ✅ 해결 |
| **파일** | `modules/keypair/main.tf` |

---

### P-24 · EPAS `epas_engine_version_id = ""` — min_length 검증 오류

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | 🔄 진행중 |
| **증상** | EPAS 클러스터 생성 시 `epas_engine_version_id must be at least N characters` 또는 유사한 유효성 오류 |
| **원인** | `modules/database/variables.tf`의 `epas_engine_version_id` 기본값이 `""` (빈 문자열). SCP API는 유효한 버전 ID 필수 |
| **해결** | `samsungcloudplatformv2_postgresql_engine_version` data source를 `environments/data.tf`에 추가. 조회된 최신 버전 ID를 `epas_engine_version_id`에 주입 |
| **상태** | **진행 중** — data source 추가 완료, `modules/environment/main.tf`에서 database_epas 모듈 호출 시 `epas_engine_version_id` 연결 필요 |
| **파일** | `environments/data.tf`, `modules/environment/main.tf` |

---

### P-25 · Redis `retention_period_day must be between 1 and 1` — archive_frequency_minute 변경 후에도 지속

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ❌ 미해결 |
| **증상** | `Error creating cluster: retention_period_day must be between 1 and 1` — `archive_frequency_minute = 1440` 설정 후에도 동일 오류 |
| **원인** | Redis(Cachestore) DBaaS는 `backup_retention_days` 허용 범위가 `1~1` (1일 고정). 현재 `redis_backup_retention_days = 1`로 설정되어 있으나 다른 파라미터가 충돌 가능 |
| **해결 방법** | ① `samsungcloudplatformv2_cachestore_engine_version` data source 추가 완료 → `redis_engine_version_id` 자동 주입. ② `contents[0].id` 패턴으로 최신 버전 ID 조회 |
| **상태** | 🔄 **진행 중** — data source 추가 완료, apply 재시도 후 결과 확인 필요 |
| **파일** | `modules/database/main.tf`, `modules/environment/main.tf` |

---

### P-26 · SKE 클러스터 404 — `cluster_volume_id` 또는 `image_os/image_os_version` 미설정

| 항목 | 내용 |
|------|------|
| **심각도** | 🔴 Critical |
| **해결 상태** | ❌ 미해결 |
| **증상** | `Error Creating Cluster: 404 Not Found` |
| **원인** | ① `cluster_volume_id = ""` — 볼륨 ID 미설정 시 404 가능성. ② 노드풀 `image_os`, `image_os_version` 미설정 — SCP SKE가 요구할 수 있음. ③ `k8s_version = "v1.33.5"` SCP 미지원 가능성 (v1.32.8, v1.31.8 지원 확인됨) |
| **해결 방법** | ① SCP 콘솔 > SKE에서 지원 K8s 버전 목록 확인. ② `cluster_volume_id` 필수 여부 확인 (volume data source 또는 resource 추가 필요). ③ `node_pools`에 `image_os`, `image_os_version` 명시 검토 |
| **상태** | **미해결** — SCP 콘솔에서 지원 버전 및 볼륨 필수 여부 확인 필요 |
| **파일** | `environments/dev.tfvars`, `modules/ske-cluster/main.tf` |

---

### P-27 · Bastion/Squid Server ACTIVE 미전환 — `bastion_spec = "s1.large"` 유효성 미확인

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | 🔄 진행중 |
| **증상** | `Error Creating Server: Invalid server state. Server state must be 'ACTIVE' during creation. State: ` |
| **원인** | 이미지 ID는 data source로 동적 조회 성공(`65d2d2c7-...`). 남은 원인: ① `bastion_spec = "s1.large"` — SCP에서 이 server_type이 유효한지 미확인. ② 키페어 409 문제(P-23) 미해결로 VM 생성 자체가 차단될 수 있음 |
| **해결 방법** | ① P-23 해결(키페어 삭제) 후 재시도. ② 실패 지속 시 SCP 콘솔 > Compute > Instances 생성 화면에서 지원 server_type 목록 확인 |
| **상태** | **미해결** — P-23 해결 후 재시도 필요 |
| **파일** | `environments/dev.tfvars` (`bastion_spec`, `squid_spec`) |

---

### P-28 · 키페어 `private_key` output 누락

| 항목 | 내용 |
|------|------|
| **심각도** | 🟡 Medium |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `modules/keypair/outputs.tf`에 `name` output만 존재. 생성된 SSH 개인키를 사용자가 받을 방법 없음 |
| **원인** | 초기 keypair 모듈 구현 시 `private_key` output 누락 |
| **해결** | `modules/keypair/outputs.tf`에 `sensitive = true`인 `private_key` output 추가. `modules/environment/outputs.tf`에 `bastion_private_key`, `squid_private_key` output 추가 |
| **상태** | ✅ 해결 |
| **파일** | `modules/keypair/outputs.tf`, `modules/environment/outputs.tf` |

---

### P-29 · `make` 명령 zsh autoload 충돌

| 항목 | 내용 |
|------|------|
| **심각도** | 🟢 Low |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `make plan ENV=dev` 실행 시 `(eval):1: make: function definition file not found` |
| **원인** | macOS zsh에서 `make`가 autoload 함수로 선언되어 있으나 정의 파일이 없음 |
| **해결** | `/usr/bin/make` 직접 사용 또는 `tofu` 명령 직접 실행. 또는 `source ~/.zshrc` 전처리 |
| **파일** | 해당 없음 (셸 환경 이슈) |

---

### P-30 · SCP API 429 Too Many Requests — Squid SG 규칙 병렬 refresh 과부하

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `tofu plan` 실행 시 Squid SG 규칙 50개+ 동시 refresh 중 `429 Too Many Requests` 반복 |
| **원인** | SCP API rate limit. Squid egress 규칙이 많아 병렬 API 호출이 한계 초과 |
| **해결** | `-refresh=false` 옵션 사용 (state 캐시 사용) 또는 `-parallelism=5`로 동시성 제한 |
| **파일** | 없음 (운영 절차) |

```bash
# 권장 실행 방법
tofu plan -var-file="dev.tfvars" -out="dev.tfplan" -refresh=false
tofu apply "dev.tfplan"
```

---

### P-31 · `bastion_keypair_name` / `squid_keypair_name` 기본값 `"default-keypair"` — coalesce 오동작

| 항목 | 내용 |
|------|------|
| **심각도** | 🟡 Medium |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `coalesce(var.bastion_keypair_name, "${var.environment}-bastion-keypair")`가 `"dev-bastion-keypair"` 대신 `"default-keypair"` 반환 |
| **원인** | `environments/variables.tf`의 기본값이 `"default-keypair"` (빈 문자열이 아닌 유효한 문자열). `coalesce`는 빈 문자열 `""`도 유효값으로 처리하므로 fallback이 동작하지 않음 |
| **해결** | `bastion_keypair_name`, `squid_keypair_name` 기본값을 `"default-keypair"` → `null`로 변경. `null`이면 `coalesce`가 다음 값(`"${environment}-bastion-keypair"`)을 반환 |
| **파일** | `environments/variables.tf`, `modules/environment/variables.tf` |

```hcl
# 변경 전
variable "bastion_keypair_name" {
  default = "default-keypair"  # coalesce 오동작 원인
}

# 변경 후
variable "bastion_keypair_name" {
  default = null  # coalesce("dev-bastion-keypair" fallback 동작)
}
```

---

### P-32 · SCP 키페어 API rename 미지원 — in-place update 불가

| 항목 | 내용 |
|------|------|
| **심각도** | 🟡 Medium |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `tofu apply` 시 keypair `name` 변경 시도 → `Error Updating Keypair` |
| **원인** | SCP `samsungcloudplatformv2_virtualserver_keypair` 리소스는 이름 변경(rename) API를 지원하지 않음 |
| **해결** | `tofu destroy -target=<keypair_resource> -var-file=dev.tfvars -auto-approve` 후 `tofu apply -target=<keypair_resource> -var-file=dev.tfvars -auto-approve`로 삭제 후 재생성 |
| **파일** | `modules/keypair/main.tf` |

```bash
# 절차
tofu destroy -target='module.environment.module.keypair_bastion.samsungcloudplatformv2_virtualserver_keypair.keypair' \
  -var-file="dev.tfvars" -auto-approve

tofu apply -target='module.environment.module.keypair_bastion.samsungcloudplatformv2_virtualserver_keypair.keypair' \
  -var-file="dev.tfvars" -auto-approve
```

---

### P-33 · state stale 참조 — SCP에서 삭제된 키페어가 state에 잔존

| 항목 | 내용 |
|------|------|
| **심각도** | 🟡 Medium |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `tofu plan` 시 `Could not read keypair name default-keypair: 404 Not Found` |
| **원인** | SCP 콘솔에서 수동 삭제된 keypair가 tofu state에 잔존하여 refresh 시 404 발생 |
| **해결** | `tofu state rm '<resource_address>'`로 stale 항목 제거 후 plan 재실행 |
| **파일** | state 관리 |

```bash
tofu state rm 'module.environment.module.keypair_bastion.samsungcloudplatformv2_virtualserver_keypair.keypair'
```

---

### P-34 · Bastion/Squid VM "Invalid server state. State: " — 근본 원인 미특정 (진행 중)

| 항목 | 내용 |
|------|------|
| **심각도** | 🔴 Critical |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `Error Creating Server: Invalid server state. Server state must be 'ACTIVE' during creation. State: ` (State 값이 **빈 문자열**) |
| **영향 리소스** | `bastion_k8s_mgr`, `bastion_db`, `squid` (VM 3개 전체) |
| **이전 조치** | P-22(이미지 ID 수정), P-23(키페어 재생성) → 여전히 동일 오류 |
| **현재 상태** | **미해결** — 격리 테스트 진행 중 |
| **파일** | `modules/bastion/main.tf`, `modules/squid-proxy/main.tf`, `environments/dev.tfvars` |

#### 이번 세션 격리 테스트 결과

아래 조건을 **모두 제거**해도 오류 동일 (→ 해당 항목은 원인 아님):

| 테스트 항목 | 결과 |
|------------|------|
| `image_id` 제거 (SCP 기본값 자동 할당) | ❌ 동일 오류 |
| `public_ip_id` 제거 | ❌ 동일 오류 |
| `security_groups` 제거 | ❌ 동일 오류 |
| `server_type_id = "s1v2m4"` → `"s1v4m8"` 변경 | ❌ 동일 오류 |

#### 근본 원인 확인 (SCP 콘솔)

SCP 콘솔 VM 생성 화면에서 확인:
> **"Capacity can be set by entering the number of units provided in 8GB units."**
> Default OS: 2 units = **16 GB**

→ SCP VM 디스크는 **8GB 배수만 허용**: 16, 24, 32, 40, 48, **56, 64**, 72 ...
→ `boot_volume.size = 50` → 8의 배수가 아님 → SCP API가 invalid 처리 → 빈 state 반환

추가 확인:
- `server_type_id = "s1v2m4"` 포맷은 콘솔에서 `s1v1m2` 형식으로 확인 → **포맷 자체는 정상**
- Ubuntu 24.04 이미지는 standalone VM에서도 사용 가능

#### 해결 방법

`boot_volume.size = 50` → `64` (8GB × 8 units)로 변경. bastion/main.tf 임시 제거 항목 원복.

```hcl
boot_volume = {
  size = 64   # 8GB 단위: 8 units × 8GB = 64GB ✅
  type = "SSD"
  delete_on_termination = true
}
```

**변경 파일**: `modules/bastion/main.tf`, `modules/squid-proxy/main.tf` ✅ 수정 완료

#### 추가 확인 — 최솟값은 16GB (2 units)

SCP 콘솔 확인 결과 최솟값은 **16GB** (8GB × 2 units). `size = 64` → `size = 16`으로 재수정.

최종 설정:
```hcl
boot_volume = {
  size                  = 16   # SCP 디스크: GB 단위, 8의 배수. 최솟값 16GB (2 units × 8GB)
  type                  = "SSD"
  delete_on_termination = true
}
```

---

### P-35 · VM `state = "ACTIVE"` 필드 누락 — "Invalid server state" 오류의 진짜 근본 원인

| 항목 | 내용 |
|------|------|
| **심각도** | 🔴 Critical |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `Error Creating Server: Invalid server state. Server state must be 'ACTIVE' during creation. State: ` |
| **원인** | `samsungcloudplatformv2_virtualserver_server` 리소스에 **`state = "ACTIVE"` 필드가 없음**. SCP Provider가 리소스에서 state 값을 읽어 API에 전달하는데, 필드 자체가 없으면 빈 문자열(`""`)로 전달되어 유효하지 않은 상태값 오류 발생. P-34의 `boot_volume.size` 문제와 복합 발생 |
| **해결** | `samsungcloudplatformv2_virtualserver_server` 리소스에 `state = "ACTIVE"` 추가 (bastion, squid-proxy 모두) |
| **파일** | `modules/bastion/main.tf`, `modules/squid-proxy/main.tf` |
| **상태** | ✅ 해결 |

```hcl
resource "samsungcloudplatformv2_virtualserver_server" "bastion" {
  name           = "${var.environment}-bastion-${var.bastion_type}"
  server_type_id = var.bastion_spec
  state          = "ACTIVE"   # ← 이 필드가 누락되면 API에 빈 문자열 전달 → 오류
  image_id       = var.bastion_image_id != "" ? var.bastion_image_id : null
  keypair_name   = var.keypair_name
  ...
}
```

---

### P-36 · LB `layer_type` 필드 누락 — "Invalid value for layer type: " (400)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `Error creating loadbalancer: Invalid value for layer type: . Must be one of: {'L7', 'L4'}` |
| **원인** | `loadbalancer_create` 블록에 `layer_type` 필드 누락. SCP LB는 L4(TCP/UDP) 또는 L7(HTTP/HTTPS) 레이어를 명시해야 함 |
| **해결** | `loadbalancer_create`에 `layer_type = var.lb_layer` 추가. `variables.tf`에 `lb_layer` 변수 추가 (기본값 `"L4"`) |
| **파일** | `modules/load-balancer/main.tf`, `modules/load-balancer/variables.tf` |
| **상태** | ✅ 해결 |

```hcl
loadbalancer_create = {
  name       = var.lb_name
  vpc_id     = var.vpc_id
  subnet_id  = var.subnet_id
  layer_type = var.lb_layer   # "L4" 또는 "L7"
}
```

---

### P-37 · LB Server Group `lb_method` / `vpc_id` / `subnet_id` 누락 (400)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `Error creating lb_server_group: Input should be 'ROUND_ROBIN', 'LEAST_CONNECTION', 'IP_HASH', 'WEIGHTED_ROUND_ROBIN', 'WEIGHTED_LEAST_CONNECTION'` |
| **원인** | `lb_server_group_create` 블록에서 필드명이 `algorithm` (잘못됨) → `lb_method` (정확). 또한 `vpc_id`, `subnet_id`도 필수였으나 누락. `tofu providers schema -json`으로 정확한 필드명 확인 |
| **해결** | `lb_server_group_create`에 `lb_method = var.lb_algorithm`, `vpc_id`, `subnet_id` 추가. `variables.tf`에 `lb_algorithm` 변수 추가 |
| **파일** | `modules/load-balancer/main.tf`, `modules/load-balancer/variables.tf` |
| **상태** | ✅ 해결 |

```hcl
lb_server_group_create = {
  name      = var.server_group_name
  protocol  = var.server_group_protocol
  lb_method = var.lb_algorithm   # ← "algorithm" → "lb_method"
  vpc_id    = var.vpc_id         # ← 필수 (누락됨)
  subnet_id = var.subnet_id      # ← 필수 (누락됨)
}
```

> 팁: `tofu providers schema -json | jq '.provider_schemas["..."].resource_schemas["samsungcloudplatformv2_loadbalancer_lb_server_group"]'`으로 정확한 스키마 확인 가능

---

### P-38 · LB Listener `routing_action` 필드 누락 (400)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `Error creating lb_listener: Input should be 'LB_SERVER_GROUP' or 'URL_REDIRECT'` |
| **원인** | `lb_listener_create` 블록에 `routing_action` 필드 누락. SCP LB 리스너는 트래픽을 어디로 라우팅할지 명시 필요 |
| **해결** | `lb_listener_create`에 `routing_action = "LB_SERVER_GROUP"` 추가 (서버 그룹으로 라우팅) |
| **파일** | `modules/load-balancer/main.tf` |
| **상태** | ✅ 해결 |

```hcl
lb_listener_create = {
  name            = "${var.lb_name}-listener"
  loadbalancer_id = samsungcloudplatformv2_loadbalancer_loadbalancer.main.id
  server_group_id = samsungcloudplatformv2_loadbalancer_lb_server_group.main.id
  protocol        = var.lb_service_protocol
  service_port    = var.lb_service_port
  routing_action  = "LB_SERVER_GROUP"   # ← 누락 시 400 오류
}
```

---

### P-39 · IGW 방화벽 규칙 미생성 — `create_firewall = false` 기본값

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | VPC IGW 방화벽 객체는 존재(`firewall_enabled = true`)하나, 방화벽 규칙이 하나도 생성되지 않음 |
| **원인** | `create_firewall = false` (dev.tfvars 기본값). `igw_ingress`, `igw_egress`, `igw_egress_deny_all` 리소스가 모두 이 플래그에 의존 |
| **부수 문제** | `enable_proxy_nat_gateway = false`인 환경에서 `create_firewall = true`만 설정하면 `igw_egress_deny_all`이 생성되어 Squid VM 아웃바운드 전체 차단 |
| **해결** | ① `create_firewall = true`로 변경. ② `igw_egress_deny_all`에 `&& var.enable_proxy_nat_gateway` 조건 추가. ③ `firewall_rules`에 SSH 인바운드 규칙(admin_cidr) 추가. ④ `enable_proxy_nat_gateway` 변수를 environments 레벨에 추가 |
| **파일** | `environments/dev.tfvars`, `environments/main.tf`, `environments/variables.tf`, `modules/environment/main.tf` |
| **상태** | ✅ 해결 |

```hcl
# modules/environment/main.tf — igw_egress_deny_all 조건 수정
resource "samsungcloudplatformv2_firewall_firewall_rule" "igw_egress_deny_all" {
  count = var.create_firewall && var.enable_proxy_nat_gateway ? 1 : 0
  # enable_proxy_nat_gateway=false → egress allow 규칙 없음 → deny-all 생성 금지
}

# environments/main.tf — SSH 인바운드 규칙 추가
firewall_rules = var.create_firewall ? flatten([
  [{ name="deny-all-ingress", action="DENY", ... }],
  [for cidr in var.admin_cidr : { name="allow-ssh-ingress-...", dst_port="22", ... }],
  [for cidr in var.user_access_cidr : { name="allow-https-ingress-...", dst_port="443", ... }]
]) : []
```

---

### P-40 · IGW 방화벽 규칙 400 — `destination_address = ["0.0.0.0/0"]` 금지

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `igw_ingress` 리소스 생성 시 `400 Bad Request: Unknown error` 반환, 모든 방화벽 규칙 생성 실패 |
| **원인** | SCP IGW 방화벽 API는 `source_address` 및 `destination_address`에 `0.0.0.0/0` 사용을 금지. `igw_ingress`의 `destination_address = ["0.0.0.0/0"]`, `igw_egress_deny_all`의 `source/destination = ["0.0.0.0/0"]`이 모두 해당 |
| **해결** | ① `igw_ingress` 제거 → Bastion/Squid 공인 IP를 destination으로 명시한 4개 전용 리소스로 교체. ② `igw_egress_deny_all` 제거 (SCP IGW 기본 deny 정책으로 대체). ③ `deny-all-ingress` (src=0.0.0.0/0) 규칙 제거 |
| **파일** | `modules/environment/main.tf`, `environments/main.tf` |
| **상태** | ✅ 해결 |

```hcl
# 교체 후 — 0.0.0.0/0 없이 구체적 공인 IP 지정
resource "samsungcloudplatformv2_firewall_firewall_rule" "igw_ssh_bastion_k8s" {
  for_each = var.create_firewall && length(var.admin_cidr) > 0 ? toset(var.admin_cidr) : toset([])
  firewall_rule_create = {
    source_address      = [each.value]
    destination_address = [module.bastion_k8s_mgr.bastion_public_ip]  # 공인 IP 명시
    service             = [{ service_type = "TCP", service_value = "22" }]
  }
}
```

---

### P-41 · User LB IP Terraform 미노출 — HTTPS 인바운드 규칙 chicken-and-egg

| 항목 | 내용 |
|------|------|
| **심각도** | 🟡 Medium |
| **해결 상태** | ⚠️ 우회책 있음 |
| **증상** | `user_access_cidr → User LB` HTTPS 인바운드 규칙 생성 시 LB IP를 참조할 수 없음 |
| **원인** | `samsungcloudplatformv2_loadbalancer_loadbalancer` 리소스가 LB IP 속성을 provider 레벨에서 노출하지 않음 (`lb_ip = null`). apply 이전에 IP를 알 수 없는 chicken-and-egg 구조 |
| **해결** | `user_lb_ip` 변수 추가 (기본값 `""`). 비어있으면 규칙 미생성. apply 1단계 후 콘솔에서 LB IP 확인 → tfvars 입력 → apply 2단계 |
| **파일** | `modules/environment/variables.tf`, `environments/variables.tf`, `environments/dev.tfvars` |
| **상태** | ✅ 해결 (2단계 apply 필요) |

```hcl
# 1단계: user_lb_ip 미입력 → 규칙 스킵
resource "samsungcloudplatformv2_firewall_firewall_rule" "igw_https_user_lb" {
  for_each = var.create_firewall && var.user_lb_ip != "" && length(var.user_access_cidr) > 0 ? toset(var.user_access_cidr) : toset([])
  # 2단계: dev.tfvars에 user_lb_ip = "콘솔에서 확인한 IP" 입력 후 apply
}
```

---

### P-42 · `tofu apply` 429 Too Many Requests — SCP API 레이트 리밋

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | apply 중 다수의 `Error Reading security group rule: 429 Too Many Requests` 오류. `Reason: Error parsing error body: unexpected end of JSON input` |
| **원인** | Terraform 기본 병렬 실행(`-parallelism=10`)으로 SCP API에 동시 요청이 집중될 경우 레이트 리밋 초과. 보안 그룹 규칙이 많을수록 refresh 단계에서 429 빈발 |
| **해결** | `-parallelism=3` 옵션으로 동시 요청 수 제한 후 apply. 또는 `tofu refresh` 선행 후 apply |
| **재발 방지** | 대규모 인프라 최초 apply 시 `-parallelism=3 ~ 5` 사용 권장. SCP Provider는 별도 rate-limit 설정 미지원 |
| **파일** | N/A (실행 옵션) |
| **상태** | ✅ 해결 |

```bash
# 해결 명령
tofu refresh -var-file=dev.tfvars          # 상태 동기화 (429 해소 대기)
sleep 60
tofu apply -var-file=dev.tfvars -parallelism=3 -auto-approve
```

---

### P-43 · User LB 반복 ERROR 상태 — SCP LB API v1.2 deprecated

| 항목 | 내용 |
|------|------|
| **심각도** | 🔴 Critical |
| **해결 상태** | ⚠️ 우회책 있음 |
| **증상** | `tofu apply` 시 `Cannot create listener. Associated Load Balancer is not in the ACTIVE state.(ERROR)` 반복. SCP 콘솔에서 동일 조건으로 LB 생성 시 30초 내 ACTIVE 전환 성공 |
| **원인** | **SCP LB SDK v1.2가 2026-03-31 만료 예정**. Terraform Provider가 deprecated API로 LB를 생성하면 ACTIVE 상태에 도달하지 못하고 ERROR 상태로 전환됨. 콘솔은 내부적으로 다른 메커니즘 사용 |
| **해결** | `enable_user_lb = false` (기본값) — User LB를 Terraform 관리 대상에서 제외. LB는 SCP 콘솔에서 수동 생성하여 ACTIVE 확인 후 운영 |
| **파일** | `environments/variables.tf`, `modules/environment/variables.tf`, `modules/environment/outputs.tf` |
| **상태** | ✅ 해결 |

```hcl
# environments/variables.tf
variable "enable_user_lb" {
  description = "User LB Terraform 관리 여부 (SCP LB API v1.2 deprecated로 인해 콘솔 수동 생성 권장, 기본값 false)"
  type        = bool
  default     = false
}
```

---

### P-44 · IGW Egress 방화벽 규칙 400 — SCP AWS IP 대역 거부

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `igw_egress_squid_direct` 규칙 생성 시 400 오류. `13.x.x.x` (AWS Korea 대역), `169.254.x.x` (link-local), UDP DNS 규칙 모두 거부 |
| **원인** | SCP IGW 방화벽 OUTBOUND 규칙은 ① AWS/클라우드 사업자 IP 대역 (`13.x.x.x` 등) 거부. ② link-local IP 거부. ③ UDP 프로토콜 OUTBOUND 규칙 미지원 가능성 |
| **해결** | `igw_egress_squid_direct` 리소스를 `for_each = {}` (비활성화). Squid ACL이 내부적으로 아웃바운드 필터링 담당. IGW OUTBOUND는 기본 허용 정책으로 운영 |
| **파일** | `modules/environment/main.tf` |
| **상태** | ✅ 해결 |

---

### P-45 · IGW 방화벽 규칙 병렬 생성 400 — DEPLOYING 상태 충돌

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `igw_ssh_bastion_k8s` (5개) 생성 직후 `igw_ssh_bastion_db` (5개) 병렬 생성 시도 → 일부/전부 400 오류 |
| **원인** | SCP IGW 방화벽은 규칙 추가 시 비동기로 DEPLOYING 상태 전환. DEPLOYING 중 추가 규칙 생성 요청 → 400 거부 |
| **해결** | ① `time_sleep` 사용 시도 → 불안정. ② `tofu apply -parallelism=1`로 모든 리소스를 순차 생성. `igw_ssh_bastion_db`에 `depends_on = [...igw_ssh_bastion_k8s]` 추가하여 k8s 룰 전체 완료 후 db 룰 생성 |
| **파일** | `modules/environment/main.tf` |
| **상태** | ✅ 해결 |

```bash
# 해결 명령
tofu apply -parallelism=1 -var-file=dev.tfvars -auto-approve
```

```hcl
resource "samsungcloudplatformv2_firewall_firewall_rule" "igw_ssh_bastion_db" {
  for_each = var.create_firewall && length(var.admin_cidr) > 0 ? toset(var.admin_cidr) : toset([])
  # igw_ssh_bastion_k8s 전체 완료 후 생성하여 DEPLOYING 충돌 방지
  depends_on = [module.vpc, module.bastion_db, samsungcloudplatformv2_firewall_firewall_rule.igw_ssh_bastion_k8s]
}
```

---

### P-46 · IGW 방화벽 exsmall 사이즈 — 최대 룰 5개 제한

| 항목 | 내용 |
|------|------|
| **심각도** | 🟡 Medium |
| **해결 상태** | ✅ 해결됨 |
| **증상** | IGW 방화벽 규칙 5개 초과 생성 시 실패. `igw_ssh_bastion_k8s` (5개) + `igw_ssh_bastion_db` (5개) = 총 10개 필요 |
| **원인** | SCP IGW 방화벽 기본 사이즈가 **exsmall** (최대 룰 5개). Terraform Provider(`samsungcloudplatformv2_vpc_internet_gateway`)에 `firewall_size` 파라미터 미노출 → Terraform으로 변경 불가 |
| **해결** | SCP 콘솔 > VPC > IGW > 방화벽 > 사이즈 변경 (exsmall → small 이상)으로 수동 업그레이드 후 `tofu apply` 재실행 |
| **파일** | 없음 (콘솔 수동 작업) |
| **상태** | ✅ 해결 (콘솔 업그레이드 후 apply 성공) |

> **참고**: `samsungcloudplatformv2_firewall_firewall` 독립 리소스는 Provider 스키마에 미존재. 방화벽 사이즈는 반드시 SCP 콘솔에서 직접 변경.

---

### P-47 · SCP API 429 Too Many Requests — Makefile 전체 `-parallelism=3` 기본화

| 항목 | 내용 |
|------|------|
| **심각도** | 🟠 High |
| **해결 상태** | ✅ 해결됨 |
| **증상** | `make apply` / `make destroy` 실행 시 보안 그룹 규칙 병렬 refresh로 인해 `429 Too Many Requests` 반복 발생 |
| **원인** | Makefile의 일부 타겟(`apply-auto`, `destroy`, `drift-detect`)에 `-parallelism` 옵션이 없어 OpenTofu 기본값(10)으로 동시 API 호출 집중 |
| **해결** | Makefile의 모든 IaC 실행 타겟에 `-parallelism=3` 추가. 아울러 `admin_cidr`에서 `122.101.136.250/32` + `122.101.136.151/32` → `122.101.136.0/24`로 집약하여 SG 규칙 수 자체를 감소 |
| **파일** | `Makefile`, `environments/{dev,staging,prod}.tfvars` |
| **상태** | ✅ 해결 |

```makefile
# Makefile — 모든 IaC 타겟에 parallelism 적용
plan:
    tofu plan -parallelism=3 ...
apply-auto:
    tofu apply -parallelism=3 ...
destroy:
    tofu destroy -parallelism=3 ...
drift-detect:
    tofu plan -parallelism=3 ...
```

> **참고**: SCP Provider에는 별도 rate-limit 설정이 없으므로 `-parallelism=3`이 현재 유일한 조절 수단.

---

### P-48 · iTop DB 타입 오설정 — PostgreSQL(5432) → MySQL(3306)

| 항목 | 내용 |
|------|------|
| **심각도** | 🟡 Medium |
| **해결 상태** | ✅ 해결됨 |
| **증상** | iTop Pod 기동 후 DB 연결 실패. `itop-db-rw:5432` 에 연결 시도하나 해당 주소 미존재 |
| **원인** | iTop은 MySQL/MariaDB 전용 CMDB 도구. 초기 구성 시 DB 타입을 `pgsql`, 포트 `5432`, 호스트 `itop-db-rw`(CNPG Read-Write 서비스명)로 잘못 설정 |
| **해결** | `db_type: mysql`, `db_port: 3306`, `db_host: itop-db` (MariaDB StatefulSet 서비스명)로 교정. 연관 파일 3개 일괄 수정 |
| **파일** | `app-manifests/itop/base/configmap.yaml`, `app-manifests/itop/base/networkpolicy.yaml`, `scripts/seed-secrets.sh` |
| **상태** | ✅ 해결 |

> **아키텍처 노트**: 프로젝트 내 DB 구성은 다음과 같이 구분됩니다.
> - **CNPG (CloudNativePG)**: PostgreSQL 전용 — `umami-db`, `langraph-agent-db`
> - **MariaDB StatefulSet**: MySQL 프로토콜 — `itop-db` (iTop CMDB 전용)

