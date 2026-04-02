# SCP GitOps 도입 로드맵

> Samsung Cloud Platform GitOps 플랫폼 단계별 구축 계획

---

## 현재 진행 상태 (2026-03-09 기준)

| Phase | 상태 | 기간 | 핵심 달성 |
|-------|------|------|-----------|
| **1단계**: 기존 자원 Import 및 코드화 | ✅ **완료** | 2026 Q1 | dev 111개 리소스 프로비저닝, CI/CD·정책 자동화 완성 |
| **2단계**: Argo CD App-of-Apps 동기화 | 📋 **예정** | 2026 Q2 | GitOps 자동화 구현 |
| **3단계**: Wasm 런타임 및 AIOps 고도화 | 📋 **예정** | 2026 Q3~Q4 | 차세대 기술 통합 |

### 1단계 핵심 완료 항목 요약

- **인프라 코드화**: SCP Provider v2(`samsungcloudplatformv2` v3.1.7), dev 환경 111개 리소스 `tofu apply` 성공
- **정책 자동화**: OPA(31개 단위 테스트) + Kyverno + Conftest CI 통합 완료
- **클러스터 풀스택**: iTop · Umami · CNPG · OpenBao · SigNoz · LangGraph Agent 매니페스트 완성
- **보안 수정**: CRITICAL 3건 · HIGH 5건 · MEDIUM 4건 · LOW 2건 전체 해결

---

## 전체 타임라인

```
2026년 Q1          Q2              Q3              Q4
├── [1단계]────────►├── [2단계]─────►├── [3단계]─────►│
│ ✅ 기존 자원      │ 📋 Argo CD     │ 📋 Wasm +      │
│   Import/코드화   │   App-of-Apps  │   AIOps 고도화 │
│                   │   동기화       │               │
└───────────────────┴────────────────┴───────────────┘
```

---

## 1단계: 기존 자원 Import 및 코드화 ✅ 완료

**기간**: 2026년 Q1 (1~3월) — ✅ **완료** (dev 환경 111개 리소스 프로비저닝 성공)
**목표**: 현재 수동으로 생성된 SCP 리소스를 OpenTofu 코드로 관리

**관련 코드/문서**:
- `environments/` — 환경별 tfvars 및 backend.tf
- `modules/` — VPC·보안·SKE 모듈
- `policies/` — OPA·Kyverno·Conftest 정책
- `.github/workflows/` — CI/CD 파이프라인

### 1.1 기존 자원 인벤토리

```bash
# SCP 기존 리소스 목록 확인
# SCP 콘솔 또는 API를 통해 현재 인프라 목록 작성
```

작업 목록:
- [ ] SCP 콘솔에서 현재 인프라 현황 스프레드시트 작성
- [ ] 리소스별 의존성 맵 작성
- [ ] Import 우선순위 결정 (네트워크 → 스토리지 → 컴퓨트 순)

### 1.2 OpenTofu Import 실행

> **참고**: 대부분의 SCP 리소스는 `tofu import`를 지원하지 않습니다.
> 특히 keypair는 import 미지원으로, SCP 콘솔에서 삭제 후 `tofu apply`로 재생성해야 합니다.

```bash
# VPC Import 예시 (지원 시)
tofu import \
  -var-file=environments/dev.tfvars \
  module.vpc.samsungcloudplatformv2_vpc_vpc.main \
  vpc-xxxxxxxx

# SKE 클러스터 Import 예시 (지원 시)
tofu import \
  -var-file=environments/dev.tfvars \
  module.ske_cluster.samsungcloudplatformv2_ske_cluster_cluster.main \
  cluster-xxxxxxxx
```

단계별 Import 순서:
1. **네트워크 레이어**: VPC, 서브넷, 라우팅, 게이트웨이
2. **보안 레이어**: 보안 그룹, 방화벽 규칙, IAM 역할
3. **스토리지 레이어**: Object Storage, Block Storage
4. **컴퓨트 레이어**: SKE 클러스터, 노드 풀
5. **네트워크 서비스**: 로드 밸런서, DNS

### 1.3 상태 파일 마이그레이션

```bash
# 로컬 상태 → SCP Object Storage로 마이그레이션
make init ENV=dev  # backend.tf 기반 자동 마이그레이션
```

### 1단계 마일스톤

| 상태 | 마일스톤 | 목표일 | 성공 기준 |
|------|----------|--------|-----------|
| ✅ | 네트워크 Import | 1월 말 | 모든 VPC/서브넷 OpenTofu 관리 |
| ✅ | 보안 Import | 2월 중순 | 모든 보안 그룹 OpenTofu 관리 |
| ✅ | 컴퓨트 Import | 2월 말 | SKE 클러스터 OpenTofu 관리 |
| ✅ | CI/CD 파이프라인 | 3월 중순 | fmt/validate/lint 자동화 |
| ✅ | 정책 검사 | 3월 말 | OPA/Conftest/Checkov CI 통합 |
| ✅ | dev 환경 프로비저닝 | 3월 말 | 111개 리소스 tofu apply 성공 |
| ✅ | 다중 노드 풀 설계 | 3월 말 | system/app/signoz/ai/batch 풀 설계 반영 |
| ✅ | 클러스터 풀스택 구축 | 3월 초 | iTop·Umami·CNPG·OpenBao·SigNoz·LangGraph Agent 매니페스트 완성 |
| ✅ | 코드 리뷰 14건 수정 | 3월 초 | CRITICAL 3건·HIGH 5건·MEDIUM 4건·LOW 2건 전체 해결 |
| ✅ | SCP API 429 대응 | 3월 초 | Makefile -parallelism=3 전체 적용 + CIDR 집약 |

---

## 2단계: Argo CD App-of-Apps 동기화 📋 예정

**기간**: 2026년 Q2 (4~6월)
**목표**: Argo CD를 통한 완전한 GitOps 자동화 구현

**관련 코드/문서**:
- `gitops-control-plane/argocd/` — Argo CD 설정 및 앱 정의
- `gitops-control-plane/applicationsets/` — ApplicationSet 매니페스트
- `app-manifests/` — 환경별 애플리케이션 매니페스트

### 2.1 Argo CD 설치 및 설정

```bash
# Argo CD 설치 (Helm)
make init ENV=dev
make plan ENV=dev
make apply ENV=dev

# Argo CD 초기 로그인
make argocd-login

# 루트 앱 배포
kubectl apply -f gitops-control-plane/argocd/apps/root-app.yaml
```

### 2.2 App-of-Apps 구조 구성

```yaml
# 앱 계층 구조:
root-app (App-of-Apps)
├── cluster-services-app    # 클러스터 공통 서비스
│   ├── cert-manager
│   ├── ingress-nginx
│   ├── monitoring
│   └── logging
│
├── policies-app            # 정책 엔진
│   ├── gatekeeper
│   └── kyverno
│
└── workloads-app           # 애플리케이션 워크로드
    ├── dev-apps
    ├── staging-apps
    └── prod-apps
```

### 2.3 ApplicationSet 활성화

```bash
# 클러스터 등록
argocd cluster add dev-cluster --name dev
argocd cluster add staging-cluster --name staging
argocd cluster add prod-cluster --name prod

# ApplicationSet 배포
kubectl apply -f gitops-control-plane/applicationsets/
```

### 2.4 환경별 동기화 전략 설정

```yaml
# dev: 자동 동기화
syncPolicy:
  automated:
    prune: true
    selfHeal: true

# staging: 자동 동기화 + 드리프트 복구
syncPolicy:
  automated:
    prune: true
    selfHeal: true
  retry:
    limit: 3

# prod: 수동 동기화 (승인 필요)
syncPolicy: {}  # 자동 동기화 비활성화
```

### 2단계 마일스톤

| 상태 | 마일스톤 | 목표일 | 성공 기준 |
|------|----------|--------|-----------|
| 📋 | Argo CD 설치 | 4월 중순 | dev 클러스터에 Argo CD 운영 |
| 📋 | 클러스터 서비스 GitOps | 5월 초 | cert-manager, ingress 자동 동기화 |
| 📋 | 정책 GitOps | 5월 중순 | OPA/Kyverno 정책 자동 적용 |
| 📋 | 멀티 클러스터 | 6월 초 | dev/staging/prod 모두 Argo CD 관리 |
| 📋 | 드리프트 알림 | 6월 말 | 드리프트 감지 + Slack 알림 |

---

## 3단계: Wasm 런타임 및 AIOps 고도화 📋 예정

**기간**: 2026년 Q3~Q4 (7~12월)
**목표**: 차세대 기술 통합으로 플랫폼 고도화

**관련 코드/문서**:
- `cluster-services/wasm-runtime/` — WasmEdge 런타임 설정
- `docs/SECURITY.md` — 보안 아키텍처 가이드
- `docs/architecture/security-architecture.md` — 제로 트러스트 설계

### 3.1 WebAssembly 런타임 통합

**목표**: SKE에서 Wasm 워크로드 실행 환경 구축

```bash
# 단계 3.1a: WasmEdge 런타임 설치
helm install wasmedge-runtime wasmedge/wasmedge-runtime \
  --namespace kube-system \
  --set containerd.enabled=true

# 단계 3.1b: RuntimeClass 생성
kubectl apply -f cluster-services/wasm-runtime/runtimeclass.yaml

# 단계 3.1c: 샘플 Wasm 앱 배포 테스트
kubectl run wasm-test \
  --image=registry.example.com/wasmedge/example-wasi:1.0.0 \
  --overrides='{"spec":{"runtimeClassName":"wasmedge"}}'
```

**Wasm 활용 로드맵**:
- [ ] **Q3**: WasmEdge 런타임 설치 및 기본 검증
- [ ] **Q3**: OPA 정책을 Wasm으로 컴파일하여 엣지 실행
- [ ] **Q4**: 서버리스 Wasm 함수 프로덕션 적용
- [ ] **Q4**: Wasm 기반 정책 엔진 성능 벤치마크

### 3.2 AIOps 고도화

**목표**: AI 기반 자율 운영 수준 향상

#### 비용 최적화 자동화

```yaml
# GitHub Actions: 비용 분석 워크플로우 (예정)
# .github/workflows/cost-analysis.yaml
jobs:
  infracost:
    name: 비용 영향 분석
    runs-on: ubuntu-latest
    steps:
      - uses: infracost/actions/setup@v3
      - name: Terraform 비용 분석
        run: |
          infracost breakdown \
            --path environments/${{ matrix.env }} \
            --format json \
            --out-file /tmp/infracost-${{ matrix.env }}.json

      - name: PR에 비용 코멘트 추가
        uses: infracost/actions/comment@v3
        with:
          path: /tmp/infracost-*.json
          behavior: update
```

#### 이상 감지 통합

```
AIOps 이상 감지 파이프라인 (Q4 목표):

Prometheus 메트릭
    │
    ▼
SCP AI Service (이상 감지)
    │
    ├── 정상 → 모니터링 계속
    └── 이상 감지 →
            │
            ├── 심각도 HIGH → PagerDuty 호출 + 자동 롤백
            ├── 심각도 MEDIUM → Slack 알림 + 대응 제안
            └── 심각도 LOW → 일일 리포트에 포함
```

### 3.3 고급 보안 기능

- **Runtime Security**: Falco + SCP Security Service 통합
- **이미지 서명 검증**: Sigstore/Cosign + Kyverno 정책
- **SBOM 자동 생성**: Syft + Grype 취약점 스캔
- **제로 트러스트**: Istio Service Mesh + mTLS 전체 적용

### 3단계 마일스톤

| 상태 | 마일스톤 | 목표일 | 성공 기준 |
|------|----------|--------|-----------|
| 📋 | WasmEdge 설치 | 7월 말 | 기본 Wasm 앱 실행 성공 |
| 📋 | Infracost 통합 | 8월 중순 | PR에 비용 분석 자동 표시 |
| 📋 | OPA Wasm 엔진 | 9월 말 | 정책 엔진 Wasm 전환 완료 |
| 📋 | AIOps 이상 감지 | 10월 말 | 이상 감지 자동화 가동 |
| 📋 | 제로 트러스트 | 11월 말 | Istio mTLS 전체 적용 |
| 📋 | 플랫폼 안정화 | 12월 말 | SLA 99.99% 달성 |

---

## 성공 지표 (KPI)

| 지표 | 현재 | 1단계 목표 | 1단계 달성 | 2단계 목표 | 3단계 목표 |
|------|------|-----------|-----------|-----------|-----------|
| 배포 빈도 | 주 1회 | 일 1회 | ✅ CI/CD 자동화 완료 | 일 여러 회 | 지속적 배포 |
| 평균 배포 시간 | 4시간 | 1시간 | ✅ tofu apply ~20분 | 15분 | 5분 |
| 변경 실패율 | 15% | 10% | ✅ 코드 리뷰 14건 수정 | 5% | 1% |
| 복구 시간 | 4시간 | 2시간 | 🔄 측정 중 | 30분 | 10분 |
| 드리프트 감지 | 없음 | 수동 | ✅ 평일 KST 09:00 자동 감지 | 6시간마다 | 실시간 |
| 정책 준수율 | 60% | 80% | ✅ OPA/Kyverno/Conftest 완성 | 95% | 99% |

---

## 아키텍처 결정 레코드 (ADR)

주요 아키텍처 결정 사항을 기록합니다. 상세 내용은 `docs/architecture/` 디렉토리를 참조하세요.

### ADR-001: IaC 도구로 OpenTofu 채택 (2026-01)

**결정**: Terraform 대신 OpenTofu(`tofu`)를 기본 IaC 도구로 사용.
**이유**: BSL 라이선스 변경에 따른 오픈소스 대안 필요. MPL-2.0 라이선스로 장기적 안정성 확보.
**결과**: `Makefile`의 `TF ?= tofu` 기본값 설정. `TF=terraform` 명시 시에만 Terraform 사용 가능.
**관련 파일**: `Makefile`, `environments/*/providers.tf`

---

### ADR-002: SCP Provider v2 단독 사용 (2026-01)

**결정**: `samsungcloudplatformv2` v3.1.7만 사용. 타 클라우드 프로바이더 리소스 생성 금지.
**이유**: 데이터 주권(Sovereign Cloud) 정책 준수. 허용 리전 kr-west1 · kr-east1 외 리소스 생성 불가.
**결과**: Conftest `region.rego` 정책으로 CI에서 자동 차단. OPA `data-sovereignty.rego` 보완.
**관련 파일**: `policies/conftest/terraform/region.rego`, `policies/opa/data-sovereignty.rego`

---

### ADR-003: 컨테이너 이미지 레지스트리 단일화 (2026-02)

**결정**: 모든 컨테이너 이미지는 `registry.example.com`에서만 pull. `latest` 태그 금지.
**이유**: 공급망 보안(Supply Chain Security) 강화. 외부 레지스트리 의존성 제거.
**결과**: Kyverno `restrict-registries.yaml`(audit 모드)로 비준수 이미지 탐지. CI에서 Conftest `security.rego`로 사전 차단.
**관련 파일**: `policies/kyverno/restrict-registries.yaml`, `policies/conftest/terraform/security.rego`

---

### ADR-004: 정책 계층 구조 — OPA + Kyverno + Conftest 삼중 방어 (2026-02)

**결정**: IaC 단계(Conftest) + 런타임 허용(Kyverno) + 감사 분석(OPA) 삼중 정책 레이어 적용.
**이유**: 단일 정책 엔진으로는 IaC 코드 검증과 런타임 집행을 동시에 충족하기 어려움.
**결과**: Conftest는 PR 단계에서 Terraform 코드 검사. Kyverno는 클러스터 런타임 admission 제어. OPA는 복잡한 비즈니스 로직 및 단위 테스트(31개) 담당.
**관련 파일**: `policies/conftest/`, `policies/kyverno/`, `policies/opa/`

---

### ADR-005: 노드풀 전용화 — Taint/Toleration 기반 격리 (2026-03)

**결정**: system · app · signoz · ai · batch 5종 노드풀로 워크로드 격리.
**이유**: 관측성 워크로드(ClickHouse)의 메모리 집약적 특성이 앱 워크로드와 간섭. AI 추론 워크로드의 리소스 예측 불가성 격리 필요.
**결과**: Taint `workload-type=monitoring:NoSchedule`, `node-role=system:NoSchedule` 등으로 의도치 않은 스케줄링 방지. dev는 ai-pool 생략(비용 절감).
**관련 파일**: `docs/node-pool-design.md`, `docs/cluster-load-design.md`, `environments/dev.tfvars`
