<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# environments/staging/ — 스테이징 환경

스테이징 환경은 프로덕션과 동일한 멀티 AZ 구성으로 최종 검증을 수행합니다.
배포 전 모든 변경사항을 여기서 충분히 검증해야 합니다.

## Purpose

- **프로덕션 검증**: 동일한 HA 구성으로 실제 배포 환경 시뮬레이션
- **리스크 최소화**: prod 배포 전 최후의 검증 단계
- **자동 동기화**: Argo CD 자동 연동 (v*.*.*-rc.* 태그 시)

## Key Files

| 파일 | 설명 |
|------|------|
| `terraform.tfvars` | 스테이징 환경 고유 변수값 (VPC CIDR, HA 활성, 이중화 리소스) |
| `.terraform/` | 초기화 후 생성되는 로컬 상태 (`.gitignore` 대상) |

## For AI Agents

### Working In This Directory

#### 배포 단계

```bash
# 1단계: 초기화
cd /Users/User/Documents/scp-gitops-gemini/environments
/usr/bin/make init ENV=staging

# 2단계: 플랜 확인
/usr/bin/make plan ENV=staging

# 3단계: 정책 검증
/usr/bin/make conftest-check ENV=staging

# 4단계: 적용 (dev 충분히 검증 후)
/usr/bin/make apply ENV=staging

# 5단계: 출력값 확인
/usr/bin/make output ENV=staging
```

#### 배포 전 체크리스트

- [ ] dev 환경에서 충분히 검증됨
- [ ] prod와의 인프라 차이점 확인
- [ ] 데이터베이스 백업 보존 설정 확인 (7일)
- [ ] NAT Gateway 활성화 (외부 통신 필요)
- [ ] 보안 그룹 규칙 검증

### Common Patterns

#### 멀티 AZ 설정 확인

```hcl
# staging.tfvars에서 멀티 AZ 구성
availability_zones = ["kr-west1a", "kr-west1b"]
db_ha              = true  # 데이터베이스 고가용성
```

#### 상태 파일 위치

```
S3 버킷: scp-gitops-tfstate-staging
상태 키: staging/terraform.tfstate
암호화: AES256
```

#### staging 환경 특성

| 항목 | 값 |
|------|-----|
| VPC CIDR | 10.20.0.0/16 |
| 가용 영역 | kr-west1a, kr-west1b (멀티 AZ) |
| system-pool 노드 | 2개 (s1v4m8) |
| app-pool 오토스케일 | 2~6 (s1v8m16) |
| signoz-pool | 1개 (s1v8m16) |
| ai-pool 오토스케일 | 1~4 (s1v8m16) |
| DB HA | true |
| DB 백업 보존 | 7일 |
| 방화벽 | false (개방) |
| 삭제 방지 | false |
| Argo CD 동기화 | v*.*.*-rc.* 태그 |

## Dependencies

**상위 수준**: `../` (공유 변수, 백엔드, 프로바이더)
**모듈**: `../../modules/environment/` 및 하위 모듈
**상태 파일**: SCP Object Storage (`scp-gitops-tfstate-staging`)

---

**참고**: 환경 간 비교는 [environments/README.md](../README.md) 참조
