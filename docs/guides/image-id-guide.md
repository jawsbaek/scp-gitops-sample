# SCP VM 이미지 ID 가이드

> `samsungcloudplatformv2` Provider v3.1.7 + OpenTofu 1.8.8 기준.
> SCP VM 및 SKE 클러스터 프로비저닝 시 이미지 ID를 조회·관리하는 방법을 설명합니다.

---

## 목차

1. [현재 설정 구조](#1-현재-설정-구조)
2. [이미지 ID 조회 방법](#2-이미지-id-조회-방법)
3. [자주 사용하는 이미지 목록](#3-자주-사용하는-이미지-목록)
4. [환경별 이미지 ID 관리](#4-환경별-이미지-id-관리)
5. [data source를 사용한 동적 조회](#5-data-source를-사용한-동적-조회)
6. [이미지 업데이트 절차](#6-이미지-업데이트-절차)
7. [변경 후 검증](#7-변경-후-검증)

---

## 1. 현재 설정 구조

`environments/main.tf`의 locals 블록에서 기본 이미지 ID를 관리합니다.

```hcl
locals {
  _ubuntu_24_04_image_id     = "b8cd519a-c8ce-4a51-ac8d-aab9888339bc"
  effective_bastion_image_id = var.bastion_image_id != "" ? var.bastion_image_id : local._ubuntu_24_04_image_id
  effective_ubuntu_image_id  = var.ubuntu_image_id  != "" ? var.ubuntu_image_id  : local._ubuntu_24_04_image_id
}
```

- `bastion_image_id` 또는 `ubuntu_image_id`가 tfvars에서 빈 문자열(`""`)이면 Ubuntu 24.04 기본값 사용
- tfvars에서 명시하면 해당 값으로 오버라이드
- 이미지 ID는 **리전별로 다릅니다**. 위 ID는 `kr-west1` 기준입니다.

---

## 2. 이미지 ID 조회 방법

### 방법 1: SCP 콘솔에서 확인 (권장)

1. SCP 콘솔(`https://service.example-cloud.com`) 접속
2. 상단 리전 선택기에서 대상 리전 선택 (`kr-west1` 또는 `kr-east1`)
3. 좌측 메뉴 → **Compute** → **Virtual Server** → **Image** 탭
4. 검색 필터에서 OS 종류(`Ubuntu`) 또는 버전(`24.04`) 입력
5. 원하는 이미지 행 클릭 → 상세 정보 팝업에서 **이미지 ID** 복사

> **주의**: 콘솔에서 조회한 이미지 ID는 선택된 리전 기준입니다. staging/prod 환경은 해당 리전에서 별도로 확인하세요.

### 방법 2: SCP CLI로 조회

SCP CLI(`scpcli`)가 설치된 환경에서 명령줄로 조회합니다.

```bash
# SCP CLI 인증 설정 (최초 1회)
scpcli configure --access-key "$SCP_ACCESS_KEY_ID" --secret-key "$SCP_SECRET_ACCESS_KEY"

# 전체 이미지 목록 조회 (kr-west1)
scpcli compute images list --region kr-west1

# OS 종류로 필터링
scpcli compute images list --region kr-west1 --os-type Ubuntu

# 특정 버전으로 필터링 (jq 활용)
scpcli compute images list --region kr-west1 --output json \
  | jq '.[] | select(.name | contains("24.04")) | {id, name, os_type}'

# kr-east1 리전 조회 (DR/staging 환경용)
scpcli compute images list --region kr-east1 --os-type Ubuntu
```

### 방법 3: OpenTofu data source로 조회 (임시 파일 패턴)

SCP CLI가 없는 환경에서 OpenTofu를 통해 이미지 목록을 조회합니다.

```bash
# 1. 임시 파일 생성
cat > environments/_tmp_image_query.tf << 'EOF'
# 임시 파일 — 이미지 ID 조회 후 반드시 삭제
data "samsungcloudplatformv2_virtualserver_images" "all" {}

output "_tmp_all_image_ids" {
  value = data.samsungcloudplatformv2_virtualserver_images.all.ids
}
EOF

# 2. 전체 이미지 ID 목록 조회
cd environments && \
  AWS_ACCESS_KEY_ID="$SCP_TF_ACCESS_KEY" \
  AWS_SECRET_ACCESS_KEY="$SCP_TF_SECRET_KEY" \
  tofu plan -var-file=dev.tfvars 2>&1 | grep "_tmp_all_image_ids" -A 20

# 3. 특정 ID의 이미지 이름 확인
cat >> environments/_tmp_image_query.tf << 'EOF'
data "samsungcloudplatformv2_virtualserver_image" "check" {
  id = "확인할-이미지-id"
}
output "_tmp_image_name" {
  value = data.samsungcloudplatformv2_virtualserver_image.check.image.name
}
EOF

# 4. 조회 완료 후 반드시 삭제
rm environments/_tmp_image_query.tf
```

> **SCP Provider 제약사항**: plural data source(`virtualserver_images`)의 `name`·`os_distro` 필터는 동작하지 않습니다. ID 목록을 받아 singular data source(`virtualserver_image`)로 이름을 개별 확인해야 합니다.

---

## 3. 자주 사용하는 이미지 목록

### kr-west1 리전 (기본 리전)

| OS | 버전 | 이미지 ID | 비고 |
|----|------|-----------|------|
| Ubuntu | 24.04 LTS | `b8cd519a-c8ce-4a51-ac8d-aab9888339bc` | 기본값 (locals 하드코딩) |
| Ubuntu | 24.04 GPU | `65d2d2c7-f156-4543-9e68-39ed9741e069` | ND 570.195.03 드라이버 포함 |
| Ubuntu | 22.04 LTS | 콘솔에서 조회 필요 | LTS 지원 2027년까지 |

### kr-east1 리전 (DR / staging 환경)

| OS | 버전 | 이미지 ID | 비고 |
|----|------|-----------|------|
| Ubuntu | 24.04 LTS | 콘솔에서 별도 조회 | 리전별 ID 상이 |
| Ubuntu | 22.04 LTS | 콘솔에서 별도 조회 | 리전별 ID 상이 |

> **중요**: 이미지 ID는 SCP 측 업데이트 시 변경될 수 있습니다. 신규 프로비저닝 전 콘솔에서 최신 ID를 재확인하세요.

---

## 4. 환경별 이미지 ID 관리

### 기본값 관리 (environments/main.tf)

모든 환경에서 공통으로 사용하는 기본 이미지 ID를 `locals`에서 관리합니다.

```hcl
# environments/main.tf
locals {
  # kr-west1 리전 기준 이미지 ID
  _ubuntu_24_04_image_id = "b8cd519a-c8ce-4a51-ac8d-aab9888339bc"

  # 환경별 오버라이드 지원 — tfvars에서 빈 문자열이면 기본값 사용
  effective_bastion_image_id = var.bastion_image_id != "" ? var.bastion_image_id : local._ubuntu_24_04_image_id
  effective_ubuntu_image_id  = var.ubuntu_image_id  != "" ? var.ubuntu_image_id  : local._ubuntu_24_04_image_id
}
```

### 환경별 오버라이드 (tfvars)

리전이 다르거나 특정 환경에서만 다른 이미지를 사용할 때 tfvars에서 오버라이드합니다.

```hcl
# environments/dev.tfvars (kr-west1)
bastion_image_id = ""  # 빈 문자열 = locals 기본값 사용
ubuntu_image_id  = ""

# environments/staging.tfvars (kr-east1 — 리전 다르면 별도 ID 필요)
bastion_image_id = "kr-east1에서-조회한-ubuntu-24-04-id"
ubuntu_image_id  = "kr-east1에서-조회한-ubuntu-24-04-id"

# environments/prod.tfvars (kr-west1 — CIS Hardened 이미지 사용 예시)
bastion_image_id = "cis-hardened-ubuntu-이미지-id"
ubuntu_image_id  = "cis-hardened-ubuntu-이미지-id"
```

### 환경별 관리 원칙

| 환경 | 리전 | 이미지 관리 방식 | 비고 |
|------|------|-----------------|------|
| dev | kr-west1 | locals 기본값 | 빈번한 재생성 가능, 최신 이미지 허용 |
| staging | kr-east1 | tfvars 오버라이드 | prod와 동일 이미지 버전 유지 권장 |
| prod | kr-west1 | tfvars 고정값 | 검증된 이미지만 사용, 변경 전 staging 검증 필수 |

---

## 5. data source를 사용한 동적 조회

이미지 ID를 tfvars에 하드코딩하는 대신 data source로 동적 조회하면 이미지 업데이트 시 코드 변경 없이 최신 이미지를 참조할 수 있습니다.

> **주의**: SCP `virtualserver_images` data source는 name/os_distro 필터가 동작하지 않아 완전한 동적 조회가 제한됩니다. 아래 패턴은 ID를 알고 있을 때 메타데이터를 검증하는 용도로 활용하세요.

### 단일 이미지 메타데이터 조회

```hcl
# modules/environment/data.tf

# 이미지 ID로 메타데이터 조회 (이름, OS 버전 검증용)
data "samsungcloudplatformv2_virtualserver_image" "ubuntu_24_04" {
  id = var.ubuntu_image_id != "" ? var.ubuntu_image_id : local._ubuntu_24_04_image_id
}

# 조회된 이미지 정보 출력 (plan 시 확인용)
output "ubuntu_image_name" {
  description = "사용 중인 Ubuntu 이미지 이름"
  value       = data.samsungcloudplatformv2_virtualserver_image.ubuntu_24_04.image.name
}
```

### 환경별 이미지 변수 정의

```hcl
# modules/environment/variables.tf

variable "ubuntu_image_id" {
  description = "Ubuntu VM 이미지 ID (빈 문자열이면 기본값 사용). 리전별로 다름 — SCP 콘솔에서 확인 필요."
  type        = string
  default     = ""

  validation {
    # UUID 형식 검증 (빈 문자열 허용)
    condition     = var.ubuntu_image_id == "" || can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.ubuntu_image_id))
    error_message = "ubuntu_image_id는 UUID 형식이어야 합니다 (예: b8cd519a-c8ce-4a51-ac8d-aab9888339bc)."
  }
}

variable "bastion_image_id" {
  description = "Bastion VM 이미지 ID (빈 문자열이면 ubuntu_image_id와 동일한 기본값 사용)."
  type        = string
  default     = ""

  validation {
    condition     = var.bastion_image_id == "" || can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.bastion_image_id))
    error_message = "bastion_image_id는 UUID 형식이어야 합니다."
  }
}
```

---

## 6. 이미지 업데이트 절차

새로운 OS 버전이 SCP에 출시되었을 때 또는 기존 이미지를 교체할 때의 절차입니다.

### 단계 1: 새 이미지 ID 조회

```bash
# SCP 콘솔 또는 CLI로 새 이미지 ID 확인
scpcli compute images list --region kr-west1 --os-type Ubuntu --output json \
  | jq '.[] | select(.name | contains("24.04")) | {id, name, created_at}' \
  | sort_by(.created_at) | reverse | head -5
```

### 단계 2: dev 환경에서 검증

```bash
# dev.tfvars에 새 이미지 ID 적용
# ubuntu_image_id = "새-이미지-id"

# plan으로 변경 범위 확인
cd environments && \
  AWS_ACCESS_KEY_ID="$SCP_TF_ACCESS_KEY" \
  AWS_SECRET_ACCESS_KEY="$SCP_TF_SECRET_KEY" \
  tofu plan -var-file=dev.tfvars -parallelism=3

# 변경 내용 확인 후 적용
/usr/bin/make apply ENV=dev
```

> **주의**: 이미지 ID 변경은 VM 재생성(`-/+ replace`)을 유발합니다. plan 출력에서 `# ... must be replaced` 여부를 반드시 확인하세요.

### 단계 3: 기존 VM 처리

이미지 ID 변경 시 기존 VM을 즉시 재생성할지 여부를 결정합니다.

```bash
# 옵션 A: 특정 리소스만 교체 (무중단 권장)
tofu apply -replace="module.environment.samsungcloudplatformv2_virtualserver_virtual_server.bastion" \
  -var-file=dev.tfvars -parallelism=3

# 옵션 B: 전체 apply (기존 VM 파괴 후 재생성 — 다운타임 발생)
/usr/bin/make apply ENV=dev
```

### 단계 4: staging → prod 순차 반영

```bash
# staging 적용 후 최소 24시간 운영 검증
/usr/bin/make apply ENV=staging

# prod 적용 전 staging 상태 확인
/usr/bin/make plan ENV=prod

# prod 적용 (수동 승인 후)
/usr/bin/make apply ENV=prod
```

### 단계 5: locals 기본값 업데이트

모든 환경에서 새 이미지가 검증되면 `environments/main.tf`의 기본값을 갱신합니다.

```hcl
# environments/main.tf
locals {
  # 업데이트: YYYY-MM-DD, 변경 이유 (예: Ubuntu 24.04.2 LTS 보안 패치)
  _ubuntu_24_04_image_id = "새-검증된-이미지-id"
}
```

---

## 7. 변경 후 검증

```bash
# 구문 검증
/usr/bin/make validate

# plan 출력에서 이미지 ID 확인
cd environments && \
  AWS_ACCESS_KEY_ID="$SCP_TF_ACCESS_KEY" \
  AWS_SECRET_ACCESS_KEY="$SCP_TF_SECRET_KEY" \
  tofu plan -var-file=dev.tfvars 2>&1 | grep "image_id"

# 적용 후 VM 상태 확인 (SCP CLI)
scpcli compute servers list --region kr-west1 --output json \
  | jq '.[] | {name, status, image_id}'
```

---

## 관련 문서

| 문서 | 내용 |
|------|------|
| [scp-provider-guide.md](./scp-provider-guide.md) | SCP Provider VM 리소스 패턴 전체 |
| [provisioning-issues.md](../provisioning-issues.md) | P-01~P-48 이슈 (boot_volume 등 VM 관련 오류) |
| [operator-guide.md](../operator-guide.md) | Day-0 프로비저닝 전체 절차 |

---

> 마지막 업데이트: 2026-03-09
