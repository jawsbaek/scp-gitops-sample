# Keypair 모듈

SCP VM SSH 키페어를 생성합니다.
Bastion, Squid Proxy, SKE 노드 등 VM 접근에 필요한 키페어를 관리합니다.

---

## 생성 리소스

| SCP 리소스 | 설명 |
|-----------|------|
| `samsungcloudplatformv2_virtualserver_keypair` | VM SSH 키페어 |

---

## 입력 변수

| 변수명 | 타입 | 기본값 | 필수 | 설명 |
|--------|------|--------|------|------|
| `name` | `string` | — | 필수 | 키페어 이름 |
| `environment` | `string` | — | 필수 | 배포 환경 (`dev`, `staging`, `prod`) |
| `tags` | `map(string)` | `{}` | 선택 | 공통 태그 |

---

## 출력 값

| 출력명 | 타입 | 설명 |
|--------|------|------|
| `name` | `string` | 생성된 키페어 이름 |
| `private_key` | `string` (sensitive) | PEM 형식 개인키 (최초 생성 시에만 제공) |

---

## 사용 예시

```hcl
module "keypair_bastion" {
  source = "../modules/keypair"

  name        = "dev-bastion-keypair"
  environment = "dev"
  tags = {
    environment = "dev"
    team        = "platform"
    managed-by  = "terraform"
  }
}

# 생성된 키페어를 Bastion 모듈에 전달
module "bastion" {
  source       = "../modules/bastion"
  keypair_name = module.keypair_bastion.name
  # ...
}

# 개인키 저장 (최초 1회)
output "bastion_private_key" {
  value     = module.keypair_bastion.private_key
  sensitive = true
}
```

```bash
# 개인키 파일 저장
tofu output -raw bastion_private_key > ~/.ssh/dev-bastion.pem
chmod 600 ~/.ssh/dev-bastion.pem
```

---

## 주의사항 및 제약사항

- **private_key 보관**: 개인키는 최초 생성 시에만 Terraform 상태에 포함됩니다. 반드시 안전한 저장소(Vault, AWS Secrets Manager 등)에 보관하세요. 분실 시 키페어를 재생성해야 합니다.
- **sensitive 출력**: `private_key`는 `sensitive = true`로 표시되어 있어 `tofu apply` 출력에서 마스킹됩니다. `tofu output -raw` 명령으로 추출하세요.
- **키페어 재생성**: 키페어 삭제 후 재생성 시 해당 키페어를 사용하는 모든 VM에 새 공개키를 수동으로 배포해야 합니다.
