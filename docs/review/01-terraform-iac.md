# 리뷰 #1: Terraform IaC 개선사항

> **범위**: `modules/`, `environments/`, `versions.tf`
> **발견일**: 2026-03-04
> **심각도 분포**: CRITICAL 3건 / HIGH 2건 / MEDIUM 3건

---

## 학습 포인트

이 프로젝트의 Terraform 구조를 이해하기 위해 먼저 전체 흐름을 파악합니다.

```
environments/{dev,staging,prod}/main.tf
  └── module "environment"  (modules/environment/)
        ├── module "vpc"           (modules/vpc/)
        ├── module "ske_cluster"   (modules/ske-cluster/)
        ├── module "database"      (modules/database/)  × EPAS, Redis
        ├── module "bastion"       (modules/bastion/)    × k8s-mgr, db
        ├── module "security"      (modules/security/)
        ├── module "load_balancer" (modules/load-balancer/)
        ├── module "object_storage"(modules/object-storage/)
        └── module "squid_proxy"   (modules/squid-proxy/)
```

각 환경(dev/staging/prod)은 `modules/environment`을 호출하고, environment 모듈이 하위 9개 모듈을 조합합니다. 이 패턴은 **Facade 모듈 패턴**이라고 합니다.

---

## CRITICAL-01: SKE 클러스터에 `prevent_destroy` 누락

**파일**: `modules/ske-cluster/main.tf:35-51`

### 현재 코드

```hcl
resource "samsungcloudplatformv2_ske_cluster" "main" {
  name                              = var.cluster_name
  kubernetes_version                = var.k8s_version
  vpc_id                            = var.vpc_id
  subnet_id                         = var.subnet_id
  # ...
  tags = merge(var.tags, {
    Name        = var.cluster_name
    Environment = var.environment
    ManagedBy   = "terraform"
  })
  # ← lifecycle 블록이 없음
}
```

### 문제점

CLAUDE.md 보안 요구사항에 명시되어 있습니다:

> *prod 환경의 critical 리소스(SKE 클러스터, VPC, DB)에 필수:*
> ```hcl
> lifecycle { prevent_destroy = true }
> ```

`terraform destroy` 또는 리소스 교체(taint/replace)가 실행되면 **프로덕션 Kubernetes 클러스터가 삭제**됩니다. 클러스터 위의 모든 워크로드, 시크릿, PVC가 함께 사라집니다.

### 학습: `prevent_destroy`란?

```hcl
lifecycle {
  prevent_destroy = true
}
```

이 설정이 있으면 Terraform이 해당 리소스를 삭제하려 할 때 **plan 단계에서 에러를 발생**시킵니다. 실수로 `terraform destroy`를 실행해도 리소스가 보호됩니다.

**주의**: `prevent_destroy`는 변수로 제어할 수 없습니다 (Terraform 제한사항). 따라서:
- prod용 모듈에서는 `true`로 고정
- dev 환경에서 삭제가 필요하면 **코드를 직접 수정**해야 합니다

### 보완 방법

`environments/prod/main.tf:113-133`에 `null_resource.prod_guard`가 있지만, 이것은 null_resource 자체를 보호하는 것이지 SKE 클러스터 리소스를 직접 보호하지 않습니다. **실제 리소스에 lifecycle을 추가**해야 합니다.

---

## CRITICAL-02: VPC에 `prevent_destroy` 누락

**파일**: `modules/vpc/main.tf:15-25`

### 현재 코드

```hcl
resource "samsungcloudplatformv2_vpc_vpc" "main" {
  name        = var.vpc_name
  cidr        = var.vpc_cidr
  description = "${var.environment} 환경 VPC - ${var.vpc_name}"
  tags = merge(var.tags, { ... })
  # ← lifecycle 블록이 없음
}
```

### 문제점

VPC는 인프라의 **기반(Foundation)** 리소스입니다. VPC가 삭제되면:

```
VPC 삭제 → 서브넷 삭제 → SKE 클러스터 고아 상태
                       → NAT Gateway 삭제 → 프라이빗 서브넷 통신 불가
                       → Bastion 접근 불가
                       → DB 네트워크 격리 깨짐
```

VPC, 퍼블릭/프라이빗 서브넷, IGW, NAT Gateway 모두에 lifecycle 보호가 필요합니다.

### 학습: 리소스 의존 관계 이해

Terraform은 `depends_on`이 없어도 참조 관계로 **암묵적 의존성**을 파악합니다. 하지만 삭제 시에는 역순으로 삭제되므로, VPC 삭제 시도 시 하위 리소스가 먼저 삭제됩니다.

---

## CRITICAL-03: Database `prevent_destroy`가 모든 환경에서 무조건 `true`

**파일**: `modules/database/main.tf:94-99` (EPAS), `:130-135` (Redis)

### 현재 코드

```hcl
lifecycle {
  # 실수로 삭제되지 않도록 보호 (기본값 true)
  # 개발 환경에서 삭제가 필요한 경우 이 값을 수동으로 false로 변경 필요
  # Terraform은 prevent_destroy를 변수로 직접 제어할 수 없으므로 코드 직접 수정 필요
  prevent_destroy = true
}
```

### 문제점

**프로덕션에서는 올바른 설정**입니다. 문제는 dev/staging 환경에서도 DB를 삭제할 수 없다는 점입니다:

- 개발 중 스키마 변경으로 DB 재생성이 필요할 때 차단됨
- `terraform destroy` 후 클린 환경 재구축이 불가능

### 학습: Terraform의 `prevent_destroy` 제한사항

```hcl
# 이렇게는 사용할 수 없습니다!
lifecycle {
  prevent_destroy = var.enable_protection  # ← ERROR: Variables not allowed
}
```

Terraform은 `lifecycle` 블록 안에서 변수/표현식 사용을 금지합니다. 이것은 설계 의도입니다 — lifecycle은 "코드 작성 시점"의 의도를 선언하는 것이지, "실행 시점"에 결정하는 것이 아닙니다.

### 대안

환경별 분기는 **모듈 외부**에서 처리해야 합니다:

1. **모듈 분리**: `modules/database-protected/` (prevent_destroy=true)와 `modules/database/` (없음) 두 버전 유지
2. **-target 활용**: dev 환경에서만 `terraform destroy -target=module.database`로 특정 리소스만 삭제
3. **현상 유지 + 문서화**: 현재 방식을 유지하되 dev 삭제 절차를 문서로 남김

---

## HIGH-01: 리전 검증(validation) 누락

**파일**: 거의 모든 모듈의 `variables.tf`

### 현재 코드 (예: `modules/vpc/variables.tf:15-19`)

```hcl
variable "region" {
  description = "리소스를 생성할 SCP 리전 (예: KR-1)"
  type        = string
  default     = "KR-1"
  # ← validation 블록이 없음
}
```

### 문제점

CLAUDE.md: *"허용 리전: **KR-1, KR-2만 허용** (다른 리전 사용 금지)"*

기본값이 `KR-1`이라서 평소에는 문제가 없지만, 누군가 `terraform.tfvars`에 `region = "US-1"`을 넣으면 **plan까지 성공**합니다. apply 단계에서 SCP API가 거부하지만, 이는 너무 늦은 시점입니다.

### 학습: Terraform `validation` 블록

```hcl
variable "region" {
  description = "리소스를 생성할 SCP 리전"
  type        = string
  default     = "KR-1"
  validation {
    condition     = contains(["KR-1", "KR-2"], var.region)
    error_message = "region은 KR-1 또는 KR-2만 허용됩니다 (데이터 주권 정책)."
  }
}
```

`validation`은 **plan 시점**에서 즉시 에러를 발생시킵니다. "빨리 실패하는(Fail Fast)" 원칙의 좋은 예입니다.

### 영향 받는 모듈

| 모듈 | 파일 위치 |
|------|-----------|
| vpc | `modules/vpc/variables.tf:15-19` |
| ske-cluster | `modules/ske-cluster/variables.tf:15-19` |
| database | `modules/database/variables.tf:58-62` |
| bastion | `modules/bastion/variables.tf:56-60` |
| security | `modules/security/variables.tf:19-23` |
| object-storage | `modules/object-storage/variables.tf:9-13` |
| squid-proxy | `modules/squid-proxy/variables.tf:64-68` |

**잘 된 사례 참고**: `modules/database/variables.tf:4-11`의 `db_type` 검증은 올바르게 구현되어 있습니다.

---

## HIGH-02: Bastion 이미지 ID 기본값이 빈 문자열

**파일**: `modules/bastion/variables.tf:39-43`

### 현재 코드

```hcl
variable "bastion_image_id" {
  description = "Bastion VM 이미지 ID (registry.example.com 내부 이미지)"
  type        = string
  default     = ""
}
```

### 문제점

빈 문자열 기본값은 `terraform plan`을 통과하지만, `apply` 시 SCP API에서 **불명확한 에러**를 반환합니다. 필수 값은 `default`를 제거하거나 validation을 추가해야 합니다.

### 수정 예시

```hcl
variable "bastion_image_id" {
  description = "Bastion VM 이미지 ID (필수)"
  type        = string
  # default 제거 → 반드시 tfvars에서 지정해야 함
}
```

---

## MEDIUM-01: 환경 간 코드 중복 (~90%)

**파일**: `environments/{dev,staging,prod}/main.tf`

### 현재 상태

세 환경의 `main.tf`가 80줄 이상 거의 동일합니다. 차이점은:

| 설정 | dev | staging | prod |
|------|-----|---------|------|
| `enable_ha` | false | true | true |
| `enable_nat_gateway` | false | true | true |
| `enable_public_endpoint` | true | false | false |
| `squid_enabled` | false | true | true |
| `create_firewall` | false | false | true |
| `user_lb_size` | "small" | "medium" | "large" |

나머지 60줄 이상은 동일한 변수 전달(passthrough)입니다.

### 위험성

모듈 인터페이스에 변수가 추가되면 **3곳 모두 수정**해야 합니다. 한 곳만 빠뜨리면 환경 간 불일치가 발생합니다.

### 학습: DRY 원칙과 Terraform

Terraform에서 환경 간 중복을 줄이는 방법:
1. **terragrunt**: HCL 래퍼로 공통 설정 상속
2. **tfvars 분리**: `main.tf`는 하나만 유지하고 `dev.tfvars`, `prod.tfvars`로 값만 분리
3. **현재 방식 유지**: 환경별 main.tf가 명시적이어서 가독성은 좋음 (트레이드오프)

---

## MEDIUM-02: LB 모듈에 사용되지 않는 헬스체크 변수

**파일**: `modules/load-balancer/variables.tf:77-93` vs `main.tf:17-24`

### 현재 코드

```hcl
# variables.tf에 정의됨
variable "health_check_path" {
  default = "/health"
}
variable "health_check_port" {
  default = 8080
}
```

```hcl
# main.tf에서 사용되지 않음
resource "samsungcloudplatformv2_loadbalancer_loadbalancer" "main" {
  loadbalancer_create = {
    name        = var.lb_name
    vpc_id      = var.vpc_id
    subnet_id   = var.subnet_id
    description = "..."
  }
  # health_check_path 참조 없음!
}
```

### 학습: 데드 코드(Dead Code) 문제

사용되지 않는 변수는 혼란을 유발합니다:
- "이 변수를 설정하면 헬스체크가 적용되겠지?" → 실제로는 무시됨
- SCP Provider 제한인지, 구현 누락인지 파악할 수 없음

`.tflint.hcl`에서 `terraform_unused_declarations`가 `enabled = false`로 되어 있어 이 문제가 감지되지 않습니다.

---

## MEDIUM-03: Squid Proxy 도메인 화이트리스트 불완전

**파일**: `modules/squid-proxy/variables.tf:76-114`

### 현재 기본값

```hcl
default = [
  ".github.com",
  "registry.k8s.io",
  ".helm.sh",
  ".docker.io",
  ".docker.com",
  "gcr.io",
  "ghcr.io",
  "service.example-cloud.com",
  "service.example.internal",
]
```

### 누락된 항목

- `pypi.org`, `files.pythonhosted.org` — Python 패키지
- `registry.npmjs.org` — Node.js 패키지
- `dl.google.com` — Cloud SDK/도구

애플리케이션 빌드 시 의존성 다운로드가 실패할 수 있습니다. 환경별 `terraform.tfvars`에서 오버라이드할 수 있지만, 기본값에 포함하는 것이 운영 편의성을 높입니다.

---

## 보안 컴플라이언스 요약

| 체크 항목 | 상태 | 파일 참조 |
|-----------|------|-----------|
| SCP Provider v2 사용 | PASS | 모든 모듈의 `terraform {}` 블록 |
| auth_url 올바름 | PASS | `environments/*/providers.tf` |
| 상태 파일 암호화 | PASS | `environments/*/backend.tf` — `encrypt = true`, `sse_algorithm = "AES256"` |
| 자격 증명 하드코딩 없음 | PASS | 환경변수 기반 |
| 리전 KR-1/KR-2 기본값 | PASS | 기본값은 `KR-1` |
| 리전 validation | **FAIL** | 모든 모듈에서 누락 |
| 필수 태그 | PASS | `merge(var.tags, {...})` 패턴 |
| Prod prevent_destroy | **FAIL** | SKE, VPC 누락 |

---

## 다음 단계

이 문서의 개선사항을 검토한 뒤, 다음 문서로 넘어가세요:
- [02-gitops-control-plane.md](./02-gitops-control-plane.md) — Argo CD & ApplicationSet
