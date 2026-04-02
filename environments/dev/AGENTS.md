<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# environments/dev/ — 개발 환경

개발 환경은 단일 AZ, HA 비활성화로 비용을 최소화하는 구성입니다.
모든 변경사항은 여기서 먼저 검증한 후 staging으로 승격합니다.

## Purpose

- **빠른 반복**: 배포 및 테스트 주기 단축
- **비용 최소화**: 단일 AZ, 최소 리소스 할당
- **자동 동기화**: Argo CD 자동 연동 (main 브랜치 Push 시)

## Key Files

| 파일 | 설명 |
|------|------|
| `terraform.tfvars` | 개발 환경 고유 변수값 (VPC CIDR, 노드 수 등) |
| `.terraform/` | 초기화 후 생성되는 로컬 상태 (`.gitignore` 대상) |

## For AI Agents

### Working In This Directory

#### 배포 단계

```bash
# 1단계: 초기화
cd /Users/User/Documents/scp-gitops-gemini/environments
/usr/bin/make init ENV=dev

# 2단계: 플랜 확인
/usr/bin/make plan ENV=dev

# 3단계: 정책 검증
/usr/bin/make conftest-check ENV=dev

# 4단계: 적용
/usr/bin/make apply ENV=dev

# 5단계: 출력값 확인
/usr/bin/make output ENV=dev
```

#### 자격증명 확인

배포 전 아래 환경변수가 설정되었는지 확인:

```bash
echo $SCP_TF_ACCESS_KEY      # SCP Provider 인증
echo $SCP_TF_SECRET_KEY      # SCP Provider 인증
echo $TF_VAR_db_admin_password  # DB 관리자 비밀번호
```

### Common Patterns

#### 환경별 tfvars 적용

```bash
# 상위 디렉토리(environments/)에서 실행
cd /Users/User/Documents/scp-gitops-gemini/environments

# dev 환경 변수 사용
tofu plan -var-file=dev.tfvars
```

#### 상태 파일 위치

```
S3 버킷: scp-gitops-tfstate-dev
상태 키: dev/terraform.tfstate
암호화: AES256
```

#### dev 환경 특성

| 항목 | 값 |
|------|-----|
| VPC CIDR | 10.10.0.0/16 |
| 가용 영역 | kr-west1a (단일) |
| system-pool 노드 | 1개 (s1v8m16) |
| app-pool 오토스케일 | 1~4 (s1v8m16) |
| DB HA | false |
| 방화벽 | true |
| 삭제 방지 | false |

## Dependencies

**상위 수준**: `../` (공유 변수, 백엔드, 프로바이더)
**모듈**: `../../modules/environment/` 및 하위 모듈
**상태 파일**: SCP Object Storage (`scp-gitops-tfstate-dev`)

---

**참고**: 환경 간 비교는 [environments/README.md](../README.md) 참조
