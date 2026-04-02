<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# environments/prod/ — 프로덕션 환경

프로덕션 환경은 고가용성과 보안이 최우선입니다.
모든 배포는 팀 전체의 명시적 승인을 거쳐야 하며, 삭제 방지가 활성화됩니다.

## Purpose

- **고가용성**: 멀티 AZ, HA 활성화, 최대 노드 풀
- **삭제 방지**: 핵심 리소스에 `prevent_destroy = true` 적용
- **수동 승인**: Argo CD 동기화 수동 승인 필수

## Key Files

| 파일 | 설명 |
|------|------|
| `terraform.tfvars` | 프로덕션 환경 고유 변수값 (HA 활성, 최대 리소스) |
| `.terraform/` | 초기화 후 생성되는 로컬 상태 (`.gitignore` 대상) |

## For AI Agents

### Working In This Directory

#### 배포 단계 (매우 신중하게)

```bash
# 1단계: 초기화
cd /Users/User/Documents/scp-gitops-gemini/environments
/usr/bin/make init ENV=prod

# 2단계: 플랜 확인 및 팀 검토
/usr/bin/make plan ENV=prod
# → 출력 결과를 팀 전체와 함께 검토

# 3단계: 정책 검증
/usr/bin/make conftest-check ENV=prod

# 4단계: 팀 승인 후 적용
/usr/bin/make apply ENV=prod

# 5단계: 출력값 및 상태 확인
/usr/bin/make output ENV=prod
```

#### 배포 전 필수 체크리스트

- [ ] staging 환경에서 충분히 검증됨 (최소 1주일)
- [ ] 변경사항이 staging과 동일함을 확인
- [ ] 팀 리더 또는 아키텍트 승인 획득
- [ ] 백업 계획 수립 (특히 DB)
- [ ] 롤백 계획 준비
- [ ] 모니터링 대시보드 준비

#### Argo CD 동기화 (수동)

```bash
# 동기화 대상 확인
argocd app diff prod-app

# 수동 동기화 실행 (팀 승인 후)
argocd app sync prod-app --force

# 동기화 상태 확인
argocd app wait prod-app --health --timeout 300
```

### Common Patterns

#### 고가용성 구성 확인

```hcl
# prod.tfvars에서 HA 및 리소스 최대화
availability_zones = ["kr-west1a", "kr-west1b"]
db_ha              = true
enable_deletion_protection = true

# 노드풀 오토스케일 설정 (최대값 크게)
app_pool_min_size = 3
app_pool_max_size = 10
```

#### 삭제 방지 (`prevent_destroy`) 확인

```hcl
# main.tf에서 prod 환경 리소스 보호
lifecycle {
  prevent_destroy = var.environment == "prod" ? true : false
}
```

#### 상태 파일 위치

```
S3 버킷: scp-gitops-tfstate-prod
상태 키: prod/terraform.tfstate
암호화: AES256
잠금: 동시 apply 방지 (CI concurrency 제어)
```

#### prod 환경 특성

| 항목 | 값 |
|------|-----|
| VPC CIDR | 10.30.0.0/16 |
| 가용 영역 | kr-west1a, kr-west1b (멀티 AZ) |
| system-pool 노드 | 3개 (s1v8m16) |
| app-pool 오토스케일 | 3~10 (s1v8m16) |
| signoz-pool | 2개 (s1v8m16) |
| ai-pool 오토스케일 | 2~8 (s1v8m16) |
| batch-pool 오토스케일 | 0~5 (s1v16m32, scale-to-zero) |
| DB HA | true |
| DB 백업 보존 | 14일 |
| 방화벽 | true |
| 삭제 방지 | true (핵심 리소스) |
| Argo CD 동기화 | v*.*.* 태그 (수동 승인) |
| 배포 시간대 | 운영 시간외 (SyncWindow deny 정책 20:00~06:00) |

#### 긴급 상황 대응

```bash
# 상태 파일 백업 (삭제 방지 해제 전)
aws s3 cp \
  s3://scp-gitops-tfstate-prod/prod/terraform.tfstate \
  prod-tfstate-backup-$(date +%Y%m%d-%H%M%S).tfstate

# 삭제 방지 임시 해제 (매우 신중)
/usr/bin/make destroy ENV=prod  # 대신 수동으로 state 편집 권장
```

## Dependencies

**상위 수준**: `../` (공유 변수, 백엔드, 프로바이더)
**모듈**: `../../modules/environment/` 및 하위 모듈
**상태 파일**: SCP Object Storage (`scp-gitops-tfstate-prod`)

---

**중요**: 모든 배포는 필수적으로 다음 단계를 거칩니다:
1. dev에서 검증
2. staging에서 검증 (최소 1주)
3. 팀 승인
4. 운영 시간 외 배포
5. 배포 후 모니터링 (최소 2시간)

**참고**: 환경 간 비교는 [environments/README.md](../README.md) 참조
