# 분기별 보안 감사 체크리스트

> 감사 주기: 분기 1회 | 담당: 보안팀 + 플랫폼팀
> 🤖 = 자동화 가능 항목 (CI/CD 또는 스크립트로 검증)

## 감사 정보

| 항목 | 내용 |
|------|------|
| 감사 기간 | YYYY-QN (예: 2026-Q1) |
| 감사자 | |
| 감사일 | |
| 서명 | |

---

## 1. IaC 보안 (Terraform / OpenTofu)

| # | 항목 | 자동화 | 담당 | 증거 파일 | 완료 기준 |
|---|------|--------|------|-----------|-----------|
| 1.1 | 자격 증명 하드코딩 없음 | 🤖 | 플랫폼팀 | `security-evidence/scan-results/trufflehog-YYYYMMDD.txt` | TruffleHog/grep 스캔 결과 0건 |
| 1.2 | 상태 파일 암호화 설정 확인 (`encrypt = true`) | 🤖 | 플랫폼팀 | `environments/*/backend.tf` | 전 환경 `encrypt = true` 및 `sse_algorithm = "AES256"` 확인 |
| 1.3 | 허용 리전(kr-west1, kr-east1)만 사용 | 🤖 | 플랫폼팀 | `security-evidence/scan-results/conftest-region-YYYYMMDD.txt` | Conftest `region.rego` 정책 통과 |
| 1.4 | prod 환경 critical 리소스 `prevent_destroy = true` 설정 | 수동 | 플랫폼팀 | `environments/prod/*.tf` | DB, VPC, SKE 클러스터 전체 적용 확인 |
| 1.5 | 필수 태그(`environment`, `team`, `managed-by`) 전체 리소스 적용 | 🤖 | 플랫폼팀 | `security-evidence/scan-results/conftest-tags-YYYYMMDD.txt` | Conftest `tags.rego` 정책 통과 |
| 1.6 | `checkov` 스캔 결과 Critical 항목 0건 | 🤖 | 보안팀 | `security-evidence/scan-results/checkov-YYYYMMDD.json` | Critical 0건, High 미결 건수 기록 |

**자동화 명령어:**
```bash
# 자격 증명 하드코딩 스캔
grep -r "access_key\s*=\s*\"[A-Za-z0-9]" environments/ modules/ || echo "PASS"
# 또는 TruffleHog 사용
trufflehog filesystem . --json > security-evidence/scan-results/trufflehog-$(date +%Y%m%d).txt

# Conftest 정책 검증
cd environments && tofu plan -out=tfplan.binary && tofu show -json tfplan.binary > tfplan.json
conftest test tfplan.json -p ../../policies/conftest/terraform/

# Checkov 스캔
checkov -d environments/ --output json > security-evidence/scan-results/checkov-$(date +%Y%m%d).json
```

---

## 2. GitOps 파이프라인

| # | 항목 | 자동화 | 담당 | 증거 파일 | 완료 기준 |
|---|------|--------|------|-----------|-----------|
| 2.1 | Argo CD 미동기화 앱 없음 (모든 앱 Synced 상태) | 🤖 | 플랫폼팀 | `security-evidence/audit-logs/argocd-app-status-YYYYMMDD.txt` | `argocd app list` 출력에서 OutOfSync 0건 |
| 2.2 | 미사용 Argo CD 앱 정리 | 수동 | 플랫폼팀 | `security-evidence/audit-logs/argocd-app-list-YYYYMMDD.txt` | 배포 매니페스트에 없는 앱 0건 |
| 2.3 | GitHub Actions / GitLab CI 시크릿 만료 여부 확인 | 수동 | 보안팀 | — | SCP_TF_ACCESS_KEY, SCP_TF_SECRET_KEY 로테이션 이력 확인 (90일 이내) |
| 2.4 | Branch protection rule 활성화 (main 브랜치) | 🤖 | 보안팀 | — | PR 리뷰 최소 1인, force push 금지, 상태 체크 통과 필수 설정 확인 |
| 2.5 | PR 리뷰 없는 직접 머지 이력 없음 | 🤖 | 보안팀 | `security-evidence/audit-logs/git-direct-push-YYYYMMDD.txt` | `git log --merges` 검토 결과 0건 |
| 2.6 | GitLab CI/CD 파이프라인 실패율 및 비정상 트리거 없음 | 수동 | 플랫폼팀 | `security-evidence/audit-logs/pipeline-audit-YYYYMMDD.txt` | 비인가 파이프라인 트리거 0건 |

**자동화 명령어:**
```bash
# Argo CD 앱 상태 수집
argocd app list -o json > security-evidence/audit-logs/argocd-app-status-$(date +%Y%m%d).txt

# Branch protection 확인 (GitHub API)
gh api repos/{owner}/{repo}/branches/main/protection

# 직접 push 이력 검토 (main 브랜치)
git log --format="%H %an %ae %s" origin/main --no-merges --since="3 months ago" \
  > security-evidence/audit-logs/git-direct-push-$(date +%Y%m%d).txt
```

---

## 3. 컨테이너 보안

| # | 항목 | 자동화 | 담당 | 증거 파일 | 완료 기준 |
|---|------|--------|------|-----------|-----------|
| 3.1 | 모든 이미지 `registry.example.com`에서만 가져옴 | 🤖 | 플랫폼팀 | `security-evidence/scan-results/kyverno-registry-YYYYMMDD.txt` | Kyverno `restrict-registries` 정책 위반 0건 |
| 3.2 | `latest` 태그 사용 이미지 없음 | 🤖 | 플랫폼팀 | `security-evidence/scan-results/image-tag-audit-YYYYMMDD.txt` | `kubectl get pods -A` 출력에서 `:latest` 0건 |
| 3.3 | Kyverno 정책 위반 이벤트 검토 | 🤖 | 보안팀 | `security-evidence/audit-logs/kyverno-events-YYYYMMDD.txt` | Block 이벤트 원인 분석 완료, Audit 이벤트 추세 기록 |
| 3.4 | 특권 컨테이너(`privileged: true`) 없음 | 🤖 | 보안팀 | `security-evidence/scan-results/privileged-pods-YYYYMMDD.txt` | 전체 네임스페이스 검사 결과 0건 |
| 3.5 | SecurityContext 누락 Pod 없음 (`runAsNonRoot`, `readOnlyRootFilesystem`, `allowPrivilegeEscalation: false`) | 🤖 | 플랫폼팀 | `security-evidence/scan-results/securitycontext-YYYYMMDD.txt` | 누락 Pod 0건 (시스템 네임스페이스 제외) |

**자동화 명령어:**
```bash
# 특권 컨테이너 검사
kubectl get pods -A -o json | \
  jq '.items[] | select(.spec.containers[].securityContext.privileged==true) | .metadata.name' \
  > security-evidence/scan-results/privileged-pods-$(date +%Y%m%d).txt

# latest 태그 이미지 검사
kubectl get pods -A -o jsonpath='{range .items[*]}{.metadata.namespace}/{.metadata.name}: {range .spec.containers[*]}{.image}{"\n"}{end}{end}' | \
  grep ":latest" > security-evidence/scan-results/image-tag-audit-$(date +%Y%m%d).txt || echo "PASS"

# Kyverno 위반 이벤트 수집
kubectl get events -A --field-selector reason=PolicyViolation \
  > security-evidence/audit-logs/kyverno-events-$(date +%Y%m%d).txt
```

---

## 4. 접근 제어

| # | 항목 | 자동화 | 담당 | 증거 파일 | 완료 기준 |
|---|------|--------|------|-----------|-----------|
| 4.1 | 미사용 SCP IAM 계정 및 키 비활성화 | 수동 | 보안팀 | `security-evidence/audit-logs/iam-audit-YYYYMMDD.txt` | 90일 이상 미사용 키 0건, 퇴직자 계정 0건 |
| 4.2 | RBAC 매트릭스 최신화 확인 | 수동 | 보안팀 | `docs/security-requirements/access-control/rbac-matrix.md` | 현재 조직도와 일치, 최종 검토일 갱신 |
| 4.3 | prod 환경 직접 접근 계정 최소화 | 수동 | 보안팀 | `security-evidence/audit-logs/prod-access-YYYYMMDD.txt` | prod 네임스페이스 cluster-admin 바인딩 수 기록 및 최소화 확인 |
| 4.4 | Kubernetes ClusterRoleBinding/RoleBinding 검토 | 🤖 | 플랫폼팀 | `security-evidence/audit-logs/rbac-bindings-YYYYMMDD.txt` | cluster-admin 바인딩 수 전분기 대비 증가 없음 |
| 4.5 | OpenBao/Vault 접근 정책 검토 | 수동 | 보안팀 | `security-evidence/audit-logs/vault-policy-YYYYMMDD.txt` | 루트 토큰 미사용, 정책 최소 권한 원칙 준수 |

**자동화 명령어:**
```bash
# RBAC 바인딩 목록 수집
kubectl get clusterrolebindings,rolebindings -A -o json \
  > security-evidence/audit-logs/rbac-bindings-$(date +%Y%m%d).txt

# cluster-admin 바인딩 확인
kubectl get clusterrolebindings -o json | \
  jq '.items[] | select(.roleRef.name=="cluster-admin") | {name: .metadata.name, subjects: .subjects}'
```

---

## 5. 취약점 관리

| # | 항목 | 자동화 | 담당 | 증거 파일 | 완료 기준 |
|---|------|--------|------|-----------|-----------|
| 5.1 | Provider/모듈 버전 취약점 스캔 결과 검토 | 🤖 | 플랫폼팀 | `security-evidence/scan-results/trivy-iac-YYYYMMDD.txt` | Critical 0건, High 미결 건수 및 처리 계획 기록 |
| 5.2 | 컨테이너 이미지 CVE 스캔 결과 검토 | 🤖 | 보안팀 | `security-evidence/scan-results/trivy-images-YYYYMMDD.txt` | CVSS ≥ 9.0 (Critical) 0건, High 패치 계획 포함 |
| 5.3 | 의존성 업데이트 PR 검토 및 적용 | 수동 | 플랫폼팀 | — | Dependabot/Renovate PR 미처리 건 0건 (30일 초과) |

**자동화 명령어:**
```bash
# IaC 취약점 스캔
trivy config environments/ --format json \
  > security-evidence/scan-results/trivy-iac-$(date +%Y%m%d).txt

# 컨테이너 이미지 스캔 (Harbor API 활용)
trivy image registry.example.com/<project>/<image>:<tag> --format json \
  > security-evidence/scan-results/trivy-images-$(date +%Y%m%d).txt
```

---

## 6. 로깅 및 감사

| # | 항목 | 자동화 | 담당 | 증거 파일 | 완료 기준 |
|---|------|--------|------|-----------|-----------|
| 6.1 | SCP CloudTrail 활성화 및 로그 보관 확인 | 수동 | 보안팀 | `security-evidence/audit-logs/cloudtrail-status-YYYYMMDD.txt` | 전 환경 CloudTrail 활성, 보관 기간 ≥ 365일 |
| 6.2 | Argo CD 감사 로그 수집 및 보존 확인 | 수동 | 플랫폼팀 | `security-evidence/audit-logs/argocd-audit-YYYYMMDD.txt` | 로그 수집 중, 보존 기간 설정 확인 |
| 6.3 | Kubernetes API 서버 감사 로그 수집 확인 | 수동 | 플랫폼팀 | `security-evidence/audit-logs/k8s-audit-YYYYMMDD.txt` | Audit Policy 설정 확인, 로그 외부 저장소 전달 확인 |
| 6.4 | 이상 징후 알람 규칙 동작 확인 | 수동 | 보안팀 | — | 테스트 알람 발송 성공 (정책 위반, 비인가 접근 시나리오) |

**SCP CloudTrail 로그 수집 방법:**
```bash
# SCP CLI를 통한 CloudTrail 이벤트 조회
scp cloudtrail lookup-events \
  --start-time "$(date -d '90 days ago' '+%Y-%m-%dT%H:%M:%SZ')" \
  --end-time "$(date '+%Y-%m-%dT%H:%M:%SZ')" \
  --output json \
  > security-evidence/audit-logs/cloudtrail-$(date +%Y%m%d).json

# 특정 IAM 키 관련 이벤트 필터
scp cloudtrail lookup-events \
  --lookup-attributes AttributeKey=AccessKeyId,AttributeValue=<KEY_ID> \
  --start-time <시작시각>

# Kubernetes 감사 로그 최근 이벤트 조회 (SKE 클러스터)
kubectl get events -A --sort-by='.lastTimestamp' | tail -100 \
  > security-evidence/audit-logs/k8s-audit-$(date +%Y%m%d).txt
```

---

## 감사 결과 요약

| 구분 | 총 항목 | 통과 | 실패 | 해당없음 | 자동화 비율 |
|------|---------|------|------|---------|------------|
| IaC 보안 | 6 | | | | 5/6 (83%) |
| GitOps | 6 | | | | 3/6 (50%) |
| 컨테이너 | 5 | | | | 5/5 (100%) |
| 접근 제어 | 5 | | | | 2/5 (40%) |
| 취약점 | 3 | | | | 2/3 (67%) |
| 로깅 | 4 | | | | 1/4 (25%) |
| **합계** | **29** | | | | |

---

## 발견 사항 및 조치 계획

| 번호 | 발견 사항 | 심각도 | 담당자 | 조치 계획 | 완료 목표일 | 상태 |
|------|---------|--------|--------|---------|-----------|------|
| 1 | | Critical/High/Medium/Low | | | | 미착수/진행중/완료 |

---

## 감사 결과 보고서 템플릿

아래 내용을 복사하여 `security-evidence/compliance-evidence/audit-report-YYYY-QN.md`로 저장합니다.

```markdown
# 분기별 보안 감사 결과 보고서

## 보고서 정보

| 항목 | 내용 |
|------|------|
| 감사 기간 | YYYY-QN |
| 작성일 | YYYY-MM-DD |
| 작성자 | |
| 검토자 | |
| 배포 대상 | CISO, CTO, 플랫폼팀장 |

## 요약 (Executive Summary)

- 총 29개 항목 중 [N]개 통과, [M]개 실패, [K]개 해당없음
- 이번 분기 주요 발견 사항: [요약]
- 즉시 조치 필요 항목: [Critical/High 건수]

## 자동화 스캔 결과

| 도구 | 대상 | Critical | High | Medium | Low |
|------|------|----------|------|--------|-----|
| TruffleHog | 전체 코드 | 0 | | | |
| Checkov | IaC | | | | |
| Trivy (IaC) | environments/ | | | | |
| Trivy (Image) | registry.example.com | | | | |
| Kyverno | K8s 클러스터 | | | | |
| Conftest | tfplan | | | | |

## 섹션별 결과

### 1. IaC 보안
[결과 기술]

### 2. GitOps 파이프라인
[결과 기술]

### 3. 컨테이너 보안
[결과 기술]

### 4. 접근 제어
[결과 기술]

### 5. 취약점 관리
[결과 기술]

### 6. 로깅 및 감사
[결과 기술]

## 발견 사항 상세

### [FIND-001] 제목
- **심각도**: Critical / High / Medium / Low
- **발견 경위**: [스캔 도구 / 수동 검토]
- **영향 범위**: [환경, 시스템]
- **조치 내용**: [완료 / 진행 중 / 계획]
- **완료 예정일**: YYYY-MM-DD

## 전분기 대비 개선 사항

[이전 분기 발견 사항 처리 현황]

## 다음 분기 권고 사항

1. [권고 항목 1]
2. [권고 항목 2]

## 증거 자료 목록

| 파일 | 설명 |
|------|------|
| `security-evidence/scan-results/trufflehog-YYYYMMDD.txt` | 자격 증명 스캔 결과 |
| `security-evidence/scan-results/checkov-YYYYMMDD.json` | IaC 취약점 스캔 |
| `security-evidence/audit-logs/argocd-app-status-YYYYMMDD.txt` | Argo CD 앱 상태 |
| `security-evidence/audit-logs/rbac-bindings-YYYYMMDD.txt` | RBAC 바인딩 목록 |
| `security-evidence/audit-logs/cloudtrail-YYYYMMDD.json` | SCP CloudTrail 로그 |
```
