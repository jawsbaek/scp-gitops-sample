# Terraform / OpenTofu Provider 승인 정책

> 공급망 보안의 일환으로 IaC Provider 바이너리 도입 및 사용에 관한 정책을 정의합니다.
> 최종 갱신: 2026-03-09

## 배경

Terraform/OpenTofu Provider는 `plan`/`apply` 실행 시 로컬에서 전체 권한으로 실행됩니다.
악성 Provider 바이너리는 자격 증명 탈취, 리소스 변조 등을 일으킬 수 있습니다.

---

## Provider 승인 등급

| 등급 | 출처 | 예시 | 승인 절차 |
|------|------|------|-----------|
| **공식 (Official)** | HashiCorp 공식 레지스트리 (`registry.terraform.io/hashicorp/*`) | kubernetes, helm, tls | 자동 승인 |
| **검증됨 (Verified)** | OpenTofu 레지스트리 검증 퍼블리셔 | `alekc/kubectl` | 보안팀 검토 필요 |
| **커뮤니티 (Community)** | 미검증 퍼블리셔 | | 보안팀 심층 검토 필수 |
| **금지 (Blocked)** | | 개인 퍼블리셔, 미러링 없는 외부 | 사용 금지 |

---

## SCP Provider 고정 정책

### 현재 고정 버전: `samsungcloudplatformv2` v3.1.7

**버전을 고정하는 이유:**

1. **재현 가능성**: `3.1.7`로 고정하면 모든 환경(dev/staging/prod)에서 동일한 Provider 바이너리가 사용됩니다. `~> 3.1` 같은 유연한 제약은 마이너 업데이트 시 예기치 않은 리소스 스키마 변경을 유발할 수 있습니다.
2. **체크섬 검증**: `.terraform.lock.hcl`의 `zh:` 해시는 특정 버전 바이너리에 결합됩니다. 버전이 고정되어야 체크섬이 의미를 가집니다.
3. **SCP API 안정성**: SCP Provider는 SCP API 변경과 동기화됩니다. 검증되지 않은 버전으로 자동 업그레이드 시 API 호환성 문제가 발생할 수 있습니다.
4. **규정 준수**: SOC 2 PI1.3(처리 무결성), ISO 27001 A.8.9(구성 관리) 요구사항 충족.

```hcl
# environments/providers.tf — 버전 고정 예시
terraform {
  required_providers {
    samsungcloudplatformv2 = {
      source  = "SamsungSDSCloud/samsungcloudplatformv2"
      version = "3.1.7"  # 반드시 패치 버전까지 고정
    }
  }
}
```

### SCP Provider 업그레이드 절차

버전 고정 해제 없이 아래 절차를 따라 업그레이드합니다:

```
1. SCP Provider GitHub 릴리스 노트 확인
   https://github.com/SamsungSDSCloud/terraform-provider-samsungcloudplatformv2/releases

2. dev 환경에서 신규 버전 테스트
   a. environments/providers.tf 버전 번호 변경
   b. tofu init -upgrade
   c. tofu plan -var-file=dev.tfvars → 변경 없음 확인
   d. tofu apply -var-file=dev.tfvars → 성공 확인

3. lock 파일 재생성 (모든 플랫폼 대상)
   tofu providers lock \
     -platform=linux_amd64 \
     -platform=linux_arm64 \
     -platform=darwin_arm64

4. staging 환경 검증 후 prod 적용
   a. staging plan/apply 성공 확인
   b. prod PR 생성 → 플랫폼팀 승인 → 수동 apply

5. 이 문서 버전 기록 업데이트
```

---

## .terraform.lock.hcl 설명

`.terraform.lock.hcl`은 OpenTofu가 `tofu init` 실행 시 자동 생성하는 **Provider 체크섬 락 파일**입니다.

### 파일 구조

```hcl
# environments/.terraform.lock.hcl 실제 예시
provider "registry.terraform.io/samsungsdscloud/samsungcloudplatformv2" {
  version     = "3.1.7"
  constraints = "3.1.7"  # 정확한 버전 고정
  hashes = [
    # h1: 은 zip 아카이브 전체의 해시 (플랫폼 독립적)
    "h1:0pZvGY1VimmJXmQfQoHW9aWudUmNJQmgcTN7ZBaSVk4=",
    # zh: 는 개별 파일의 해시 (플랫폼별 바이너리 포함)
    "zh:069bb8f6c7b5b25f4c0984e76129089d126f5ad16e0162a0e9fc8a118540c81a",
    "zh:0933d8112ae2468a77d1121f7aab751f22c19956ac483b7afd2267b90612c51b",
    # ... (15개 해시)
  ]
}
```

### 해시 타입 의미

| 해시 접두사 | 의미 | 검증 대상 |
|-------------|------|-----------|
| `h1:` | Provider 패키지 zip 전체 해시 (SHA-256, base64) | 다운로드된 zip 아카이브 |
| `zh:` | zip 내 개별 파일 해시 (SHA-256, hex) | 플랫폼별 바이너리, 문서 등 |

### 왜 Git에 커밋해야 하는가

1. **공급망 공격 방지**: CI/CD 환경에서 `tofu init` 시 락 파일의 체크섬과 다운로드된 바이너리를 대조하여 변조 여부를 자동 검증합니다.
2. **재현 가능한 빌드**: 모든 팀원과 CI 환경이 동일한 Provider 바이너리를 사용하도록 보장합니다.
3. **변경 가시성**: Provider 버전 변경이 PR diff에 명시적으로 표시되어 코드 리뷰 대상이 됩니다.

```bash
# CI에서 lock 파일 일치 여부 자동 검증 (-lockfile=readonly 플래그)
tofu init -lockfile=readonly
# lock 파일과 실제 다운로드 바이너리가 불일치하면 오류로 중단
```

### lock 파일 재생성 방법

```bash
# 모든 대상 플랫폼에 대해 lock 파일 생성 후 반드시 커밋
tofu providers lock \
  -platform=linux_amd64 \
  -platform=linux_arm64 \
  -platform=darwin_arm64

# 생성 후 반드시 커밋
git add environments/.terraform.lock.hcl
git commit -m "chore: tofu lock 파일 갱신 (samsungcloudplatformv2 v3.1.7)"
```

---

## 서드파티 Provider 금지 정책

### 금지 이유

1. **공급망 보안**: 검증되지 않은 서드파티 Provider는 악성 코드 삽입 위험이 있습니다.
2. **데이터 주권**: 외부 Provider가 SCP API 호출 중 자격 증명을 탈취하거나 외부로 전송할 수 있습니다.
3. **규정 준수**: ISO 27001 A.5.23(클라우드 서비스 보안), SOC 2 CC9.2(벤더 위험 관리) 요건.

### 금지 항목

```
- registry.terraform.io/<개인 GitHub 계정>/* 형태의 미검증 Provider
- 외부 미러(GitHub Releases, S3 등)에서 직접 다운로드하는 바이너리
- 소스 미공개 바이너리 Provider
- OpenTofu 레지스트리에 등록되지 않은 Provider
- SCP 외부 클라우드(AWS, GCP, Azure 등) Provider
```

### 예외 적용 절차

불가피하게 비공식 Provider가 필요한 경우:

1. 보안팀에 공급망 보안 리뷰 요청 (GitHub 저장소 코드 리뷰 포함)
2. Provider 유지관리자 신원·조직 확인
3. 최소 6개월 이상의 릴리스 이력 및 CVE 이력 확인
4. 이 문서 "승인된 커뮤니티 Provider 목록"에 기록
5. 플랫폼팀 책임자 서명 후 PR 머지

---

## 락 파일 요구사항

- `.terraform.lock.hcl`은 반드시 Git에 커밋 (CI에서 체크섬 검증)
- PR에서 Provider 버전 변경 시 lock 파일 업데이트 필수
- CI 파이프라인: `tofu init -lockfile=readonly` 사용 (lock 파일 변경 방지)

---

## 현재 승인된 Provider 목록

### 공식(Official) Provider

| Provider | 버전 | 레지스트리 | 용도 |
|----------|------|-----------|------|
| `hashicorp/null` | 3.2.4 | registry.opentofu.org | 의존성 관리 |
| `hashicorp/time` | 0.13.1 | registry.opentofu.org | 시간 기반 리소스 |

### 검증됨(Verified) Provider

| Provider | 버전 | 레지스트리 | 용도 | 승인일 | 승인자 |
|----------|------|-----------|------|--------|--------|
| `goharbor/harbor` | 3.11.3 | registry.terraform.io | Harbor 레지스트리 관리 | 2026-02-25 | 플랫폼팀 |

### 커뮤니티(Community) — 보안팀 검토 완료

| Provider | 버전 | 출처 | 승인일 | 승인자 | 이유 |
|----------|------|------|--------|--------|------|
| `alekc/kubectl` | v2.0.2 | OpenTofu 레지스트리 등록 | 2026-02-25 | 플랫폼팀 | `gavinbunney/kubectl` OpenTofu 레지스트리 미등록(HTTP 404) 대체, near drop-in replacement |

### SCP 전용 Provider

| Provider | 버전 | 레지스트리 | 비고 |
|----------|------|-----------|------|
| `samsungsdscloud/samsungcloudplatformv2` | 3.1.7 | registry.terraform.io | SCP v2 공식 Provider, 버전 정확히 고정 |

> **SCP Provider OpenTofu 레지스트리 현황**: `SamsungSDSCloud/samsungcloudplatformv2`는 현재 OpenTofu 레지스트리(`registry.opentofu.org`)에 미등록 상태입니다. `registry.terraform.io`에서 다운로드하며, OpenTofu는 레지스트리 미러 설정 없이도 `registry.terraform.io`를 폴백으로 사용합니다.

---

## 승인자 서명

- 플랫폼팀: Sanghoon Baek (2026-02-25)

---

## 신규 Provider 도입 절차

1. 보안팀에 검토 요청 (공급망 보안 리뷰)
2. GitHub releases 서명 검증 여부 확인
3. 이 문서 "승인된 커뮤니티 Provider 목록"에 승인 기록 추가 후 PR 리뷰
4. `tofu providers lock` 실행 후 lock 파일 커밋

---

## SCP Provider SDK 만료 추적

### scp-loadbalancer SDK v1.2 만료 예정

| 항목 | 내용 |
|------|------|
| 영향 리전 | kr-west1, kr-east1 |
| SDK 버전 | scp-loadbalancer v1.2 |
| 만료일 | **2026-03-31** |
| 최초 확인 | 2026-03-08 (Provider v3.1.7 plan/apply 출력) |
| 현재 Provider | `samsungcloudplatformv2` v3.1.7 |

**증상:** `tofu plan` / `tofu apply` 실행 시 아래 Warning 출력

```
Warning: Check the warning based on the results of the pre-inspection of the current Terraform provider version.
  Supported Until - Warning scp-loadbalancer(kr-west1) [v1.2], Until Supported date 2026-03-31
  Supported Until - Warning scp-loadbalancer(kr-east1) [v1.2], Until Supported date 2026-03-31
```

**영향:** 만료일 이후 LB 관련 리소스(`samsungcloudplatformv2_loadbalancer_*`) apply 실패 가능성 있음

**조치사항:**
1. 2026-03-31 이전에 SCP Provider 최신 버전 릴리스 확인
2. 신규 버전 출시 시 위 "SCP Provider 업그레이드 절차"에 따라 적용
3. `tofu init -upgrade` → `tofu plan` → Warning 사라짐 확인 후 apply

---

## 관련 문서

- [이미지 서명 정책](./image-signing-policy.md)
- [ISO 27001 A.8.9 구성 관리](../compliance/iso27001.md)
- [SOC 2 CC9.2 벤더 위험 관리](../compliance/soc2.md)
- [`.terraform.lock.hcl`](../../../environments/.terraform.lock.hcl) — 실제 락 파일
