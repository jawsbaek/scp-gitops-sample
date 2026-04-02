# 코드 리뷰 시리즈 인덱스

> SCP GitOps 인프라 전체 코드 리뷰 문서 모음 (2026-03-04 ~ 2026-03-09)

---

## 개요

이 디렉토리는 SCP GitOps 프로젝트의 체계적인 코드 리뷰 결과를 기록합니다.
6개 도메인에 걸쳐 총 **40건**(CRITICAL 12 / HIGH 12 / MEDIUM 16)의 이슈를 발견하였고,
리뷰 #7에서 14건의 추가 지적사항을 일괄 수정했습니다.

### 리뷰 프로세스

```
1. 도메인별 코드 탐색 (Glob / Grep / Read)
      ↓
2. 심각도 분류 (CRITICAL / HIGH / MEDIUM / LOW)
      ↓
3. 학습 포인트 정리 (왜 문제인지, 어떻게 고치는지)
      ↓
4. 보안 컴플라이언스 체크 (CLAUDE.md 기준)
      ↓
5. 수정 우선순위 결정 → 코드 반영
```

### 심각도 기준

| 수준 | 기준 |
|------|------|
| **CRITICAL** | 프로덕션 장애, 데이터 유출, 정책 완전 무효화 가능 |
| **HIGH** | 보안 취약점, 기능 오작동, 운영 불가 위험 |
| **MEDIUM** | 코드 품질, 운영 불편, 부분적 기능 누락 |
| **LOW** | 주석, 네이밍, 의도 명확화 등 |

---

## 목차

| 문서 | 범위 | CRITICAL | HIGH | MEDIUM | 상태 |
|------|------|:--------:|:----:|:------:|------|
| [01 Terraform IaC](#01-terraform-iac) | `modules/`, `environments/` | 3 | 2 | 3 | 부분 수정 |
| [02 GitOps 컨트롤 플레인](#02-gitops-컨트롤-플레인) | `gitops-control-plane/` | 2 | 2 | 2 | 부분 수정 |
| [03 클러스터 서비스](#03-클러스터-서비스) | `cluster-services/` | 0 | 3 | 3 | 부분 수정 |
| [04 Policy-as-Code](#04-policy-as-code) | `policies/opa/`, `policies/kyverno/` | 4 | 2 | 2 | 향후 작업 |
| [05 CI/CD 자동화](#05-cicd-자동화) | `.github/workflows/`, `Makefile` | 2 | 2 | 3 | 향후 작업 |
| [06 앱 매니페스트](#06-앱-매니페스트) | `app-manifests/` | 1 | 1 | 3 | 부분 수정 |
| [07 코드 리뷰 수정](#07-코드-리뷰-수정) | 통합 수정 (커밋 `048d888`) | 3 | 5 | 4 | **완료** |

---

## 01 Terraform IaC

**파일**: [01-terraform-iac.md](./01-terraform-iac.md)

### 주요 발견 사항

| ID | 심각도 | 내용 | 상태 |
|----|--------|------|------|
| C1 | CRITICAL | SKE 클러스터에 `prevent_destroy` 누락 | 향후 작업 |
| C2 | CRITICAL | VPC 및 서브넷에 `prevent_destroy` 누락 | 향후 작업 |
| C3 | CRITICAL | DB `prevent_destroy`가 dev 포함 전 환경 `true` | 향후 작업 |
| H1 | HIGH | 모든 모듈에 리전 `validation` 블록 누락 | 향후 작업 |
| H2 | HIGH | Bastion 이미지 ID 기본값이 빈 문자열 | 향후 작업 |
| M1 | MEDIUM | 환경 간 `main.tf` 코드 중복 (~90%) | 향후 작업 |
| M2 | MEDIUM | LB 모듈의 미사용 헬스체크 변수 (`health_check_path`) | 향후 작업 |
| M3 | MEDIUM | Squid 프록시 도메인 화이트리스트 불완전 | 향후 작업 |

### 핵심 교훈

- `prevent_destroy`는 변수로 제어 불가 — 환경별 모듈 분리가 근본 해결책
- Terraform `validation` 블록으로 plan 단계에서 리전 정책 위반을 즉시 차단
- **잘 된 점**: SCP Provider v2 사용, 상태 파일 암호화(`sse_algorithm = "AES256"`), 환경변수 기반 자격 증명

---

## 02 GitOps 컨트롤 플레인

**파일**: [02-gitops-control-plane.md](./02-gitops-control-plane.md)

### 주요 발견 사항

| ID | 심각도 | 내용 | 상태 |
|----|--------|------|------|
| C1 | CRITICAL | ApplicationSet YAML 들여쓰기 오류 (dev/prod 2곳) | 향후 작업 |
| C2 | CRITICAL | AppProject sourceRepos에 외부 Helm 저장소 허용 | 향후 작업 |
| H1 | HIGH | dev-team RBAC에 rollback/retry 권한 누락 | 향후 작업 |
| H2 | HIGH | Argo CD Secret 생성 절차 미문서화 | 향후 작업 |
| M1 | MEDIUM | `prune: false` + `preserveResourcesOnDeletion` 조합으로 고아 리소스 축적 | 향후 작업 |
| M2 | MEDIUM | SyncWindow의 `manualSync` 설정 중복 여부 검토 필요 | 향후 작업 |

### 핵심 교훈

- YAML 들여쓰기 2칸 차이가 파싱 구조를 완전히 바꿈 — `yamllint` CI 적용 권장
- AppProject `sourceRepos`는 허용 목록(allowlist)이므로 외부 URL 포함 시 공급망 공격 벡터
- **잘 된 점**: sync-wave를 통한 배포 순서 제어, Hub-and-Spoke 아키텍처 설계

---

## 03 클러스터 서비스

**파일**: [03-cluster-services.md](./03-cluster-services.md)

### 주요 발견 사항

| ID | 심각도 | 내용 | 상태 |
|----|--------|------|------|
| H1 | HIGH | OTEL Collector 이중 배포 (SigNoz 내장 + 독립 배포) | 향후 작업 |
| H2 | HIGH | Istio mTLS가 PERMISSIVE 모드 (STRICT 전환 계획 미수립) | 향후 작업 |
| H3 | HIGH | SigNoz OIDC Secret 생성 메커니즘 없음 | 향후 작업 |
| M1 | MEDIUM | 네임스페이스에 Pod Security Standards 레이블 미적용 | **수정됨** (리뷰 #7 H3) |
| M2 | MEDIUM | ClickHouse 100Gi 볼륨 사이징 검토 필요 | 향후 작업 |
| M3 | MEDIUM | k8s-infra DaemonSet filelog checkpoint 공간 확보 필요 | 향후 작업 |

### 핵심 교훈

- OTEL Collector는 하나만 운영 — SigNoz 내장 vs 독립 배포 중 선택
- Istio PERMISSIVE → STRICT 전환은 `istio_requests_total{connection_security_policy="none"}` 지표로 평문 트래픽 0% 확인 후 수행
- **잘 된 점**: 모든 이미지 `registry.example.com` 사용, SecurityContext 전항목 적용

---

## 04 Policy-as-Code

**파일**: [04-policy-as-code.md](./04-policy-as-code.md)

### 주요 발견 사항

| ID | 심각도 | 내용 | 상태 |
|----|--------|------|------|
| C1 | CRITICAL | OPA 레지스트리 검증에 서브도메인 우회 취약점 (`startswith` vs `/` 경계) | 향후 작업 |
| C2 | CRITICAL | OPA 리전명 `kr-central-1/2` vs CLAUDE.md `KR-1/KR-2` 불일치로 정책 미작동 | 향후 작업 |
| C3 | CRITICAL | Kyverno `latest` 태그 차단 로직 오작동 (`Equals`는 와일드카드 미지원) | 향후 작업 |
| C4 | CRITICAL | Cosign 서명 키가 `xxxx` 플레이스홀더 — 모든 이미지 배포 차단 또는 서명 검증 무효 | 향후 작업 |
| H1 | HIGH | OPA `*_test.rego` 파일 전무 — CI가 0건 테스트로 성공 처리 | 향후 작업 |
| H2 | HIGH | Kyverno 예외 네임스페이스에 `vault`, `external-secrets` 누락 | 향후 작업 |
| M1 | MEDIUM | OPA root 사용자 검사가 Pod 레벨을 놓침 (컨테이너 레벨만 검사) | 향후 작업 |
| M2 | MEDIUM | Kyverno CPU 최솟값 검증 단위 변환 오류 (`100m` → `100`으로 파싱) | 향후 작업 |

### 핵심 교훈

- **정책이 존재하는 것과 작동하는 것은 다름** — 테스트 없는 정책은 거짓 안전감
- `startswith("registry.example.com", ...)` 대신 `startswith("registry.example.com/", ...)` 사용
- OPA 단위 테스트로 레지스트리 우회, 리전명 불일치를 사전 발견 가능

---

## 05 CI/CD 자동화

**파일**: [05-cicd-automation.md](./05-cicd-automation.md)

### 주요 발견 사항

| ID | 심각도 | 내용 | 상태 |
|----|--------|------|------|
| C1 | CRITICAL | OPA 테스트가 0건으로 성공 처리 + `continue-on-error: true` | 향후 작업 |
| C2 | CRITICAL | `policies/conftest/` 디렉토리 없음 — Conftest CI 단계 항상 실패 | 향후 작업 |
| H1 | HIGH | CI에서 자격 증명을 `~/.scpconf` 파일로 기록 후 정리 없음 | 향후 작업 |
| H2 | HIGH | OpenTofu 레지스트리 화이트리스트가 `/*/*` (전체 허용) | 향후 작업 |
| M1 | MEDIUM | `validate` 타겟이 `init` 없이 실행 시 실패 | 향후 작업 |
| M2 | MEDIUM | `make destroy ENV=prod` 보호 로직 미흡 (yes 한 번으로 삭제) | 향후 작업 |
| M3 | MEDIUM | TFLint 유일한 규칙이 `enabled = false` — 사실상 비활성화 | 향후 작업 |

### 핵심 교훈

- `continue-on-error: true` + 빈 테스트 디렉토리 조합은 완전한 CI 우회
- pre-commit hook에 Secret 스캔 추가 필요 (`access_key`, `secret_key` 패턴)
- **잘 된 점**: `tofu fmt` pre-commit 자동 적용, Checkov 보안 스캔 CI 적용

---

## 06 앱 매니페스트

**파일**: [06-app-manifests.md](./06-app-manifests.md)

### 주요 발견 사항

| ID | 심각도 | 내용 | 상태 |
|----|--------|------|------|
| C1 | CRITICAL | 프로덕션 이미지가 뮤터블 태그 사용 (`1.0.0` — 덮어쓰기 가능) | 향후 작업 |
| H1 | HIGH | NetworkPolicy에 OTEL Collector 이그레스 규칙 누락 (4317/4318 포트) | **수정됨** (리뷰 #7 H5) |
| M1 | MEDIUM | `nodeAffinity` 리전명이 `kr-west-2`, `kr-east-1` — CLAUDE.md `kr-west1`, `kr-east1`와 불일치 | 향후 작업 |
| M2 | MEDIUM | Prod 오버레이에 Kyverno 필수 레이블 `team` 누락 | 향후 작업 |
| M3 | MEDIUM | `TopologySpreadConstraints` maxSkew=1 + DoNotSchedule → 2노드 환경 Pod Pending 위험 | 향후 작업 |

### 핵심 교훈

- 이미지 태그 대신 다이제스트(`sha256:...`) 사용 — CI/CD에서 `crane digest`로 자동 기록
- NetworkPolicy는 DNS, DB, 모니터링(OTLP), 외부 HTTPS를 각각 별도 egress 블록으로 분리
- **잘 된 점**: SecurityContext Pod/컨테이너 레벨 모두 설정, startupProbe 활용, PDB minAvailable=2

---

## 07 코드 리뷰 수정

**파일**: [07-code-review-fixes.md](./07-code-review-fixes.md)

PR #39 머지 직후 병렬 팀 리뷰(omc team 3)로 발견된 **14건** 일괄 수정. 커밋 `048d888`.

### 수정 완료 항목

| ID | 심각도 | 내용 | 파일 |
|----|--------|------|------|
| C1 | CRITICAL | iTop DB 타입 PostgreSQL → MySQL 교정 (포트 5432→3306) | `itop/base/configmap.yaml` |
| C2 | CRITICAL | iTop NetworkPolicy DB egress 수정 (cnpg-system→itop, 5432→3306) | `itop/base/networkpolicy.yaml` |
| C3 | CRITICAL | bootstrap-openbao.sh 임시파일 `mktemp` + `chmod 600` + `trap EXIT` | `scripts/bootstrap-openbao.sh` |
| H1 | HIGH | LangGraph Worker Pod livenessProbe/readinessProbe 추가 | `langraph-agent/base/deployment-worker.yaml` |
| H2 | HIGH | Kustomize deprecated `bases:` → `resources:` 교체 | `langraph-agent/overlays/dev/kustomization.yaml` |
| H3 | HIGH | 워크로드 네임스페이스 Pod Security Standards 레이블 추가 | `namespaces/base/workload-namespaces.yaml` |
| H4 | HIGH | app-manifests 내 중복 namespace.yaml 3개 삭제 | `itop`, `umami`, `langraph-agent` |
| H5 | HIGH | LangGraph NetworkPolicy DNS/HTTPS egress 분리 | `langraph-agent/base/networkpolicy.yaml` |
| M1 | MEDIUM | itop-db StatefulSet `readOnlyRootFilesystem: true` + emptyDir 추가 | `itop-db/statefulset.yaml` |
| M2+M3 | MEDIUM | CNPG Cluster 미구성 backup/superuserSecret 섹션 제거 | `umami-db`, `langraph-agent-db` |
| M4 | MEDIUM | seed-secrets.sh iTop DB 포트/호스트 수정 | `scripts/seed-secrets.sh` |
| L1 | LOW | LangGraph OTEL 엔드포인트 네임스페이스 `signoz-dev` → `signoz` | `langraph-agent/base/configmap.yaml` |
| L2 | LOW | OpenBao `tls_disable = 1` 의도 주석 추가 | `openbao/helm-values-dev.yaml` |

---

## 전체 이슈 현황 요약

### 도메인별 집계

| 도메인 | CRITICAL | HIGH | MEDIUM | 합계 |
|--------|:--------:|:----:|:------:|:----:|
| Terraform IaC | 3 | 2 | 3 | 8 |
| GitOps 컨트롤 플레인 | 2 | 2 | 2 | 6 |
| 클러스터 서비스 | 0 | 3 | 3 | 6 |
| Policy-as-Code | 4 | 2 | 2 | 8 |
| CI/CD 자동화 | 2 | 2 | 3 | 7 |
| 앱 매니페스트 | 1 | 1 | 3 | 5 |
| **합계 (06번까지)** | **12** | **12** | **16** | **40** |

### 수정 완료 vs 향후 작업

```
수정 완료 (리뷰 #7): 14건
  ├── CRITICAL: C1(iTop DB 타입), C2(NetworkPolicy), C3(임시파일 보안)
  ├── HIGH: H1~H5
  ├── MEDIUM: M1~M4
  └── LOW: L1, L2

향후 작업: 26건
  ├── CRITICAL (우선순위 1): OPA 취약점 2건, Kyverno 오작동 2건
  ├── HIGH (우선순위 2): prevent_destroy 누락, RBAC 누락, mTLS STRICT 전환 등
  └── MEDIUM (우선순위 3): 코드 중복, TFLint, 이미지 다이제스트 등
```

### 수정 우선순위 TOP 5 (미해결 항목)

1. **SKE/VPC `prevent_destroy` 추가** (01번 C1/C2) — 프로덕션 인프라 보호
2. **ApplicationSet YAML 들여쓰기 수정** (02번 C1) — 앱 배포 정상화
3. **OPA 레지스트리 서브도메인 우회 패치 + 리전명 통일** (04번 C1/C2) — 정책 실효성
4. **OPA 테스트 파일 작성 + Conftest 정책 디렉토리 생성** (04번 H1, 05번 C2) — CI 실효성
5. **Cosign 공개키 실제 키로 교체** (04번 C4) — 이미지 서명 검증 활성화

---

## 리뷰 방법론

### 도메인 분리 리뷰

각 리뷰 문서는 단일 도메인에 집중하여 분석합니다. 도메인 간 상호작용은 별도 섹션에서 기록합니다.

### 학습 포인트 우선 정리

단순한 버그 나열이 아닌 "왜 이것이 문제인가"를 설명합니다. 팀원이 동일한 실수를 반복하지 않도록 구체적인 학습 예제를 포함합니다.

### 보안 컴플라이언스 매핑

각 이슈를 CLAUDE.md의 보안 정책 항목과 명시적으로 연결하여 규정 위반 여부를 추적합니다.

### 병렬 팀 리뷰

대규모 변경은 `omc team N` 병렬 에이전트를 활용하여 여러 도메인을 동시에 검토합니다.
