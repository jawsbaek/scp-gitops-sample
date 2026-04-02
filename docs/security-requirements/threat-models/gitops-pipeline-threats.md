# GitOps 파이프라인 위협 모델

> Git → GitLab CI/GitHub Actions → Argo CD → SKE 클러스터 파이프라인에 대한 STRIDE 위협 모델입니다.
> 최종 수정: 2026-03-09 | 방법론: STRIDE + 공급망 위협(SLSA)

---

## 시스템 범위

```
┌─────────────────────────────────────────────────────────────────────┐
│                       SCP GitOps 파이프라인                          │
│                                                                      │
│  개발자                                                               │
│   │  GPG 서명 커밋                                                    │
│   ▼                                                                  │
│  GitLab/GitHub ──MR 검토──► CI 파이프라인                             │
│   │                          │                                        │
│   │                    ┌─────┴──────┐                                 │
│   │                    │ tofu plan  │ ◄── Conftest/OPA 정책 검증      │
│   │                    │ OPA/Rego   │                                 │
│   │                    │ Kyverno    │                                 │
│   │                    └─────┬──────┘                                 │
│   │                          │ 승인 후                                 │
│   │                    tofu apply (dev/staging 자동, prod 수동)        │
│   │                          │                                        │
│   ▼                          ▼                                        │
│  Argo CD ──자동감지──► SKE 클러스터 (kr-west1 / kr-east1)             │
│   │         동기화      │                                              │
│   │                    ├── dev-apps (자동 sync)                        │
│   │                    ├── staging-apps (자동 sync)                    │
│   │                    └── prod-apps (수동 승인)                       │
│   │                                                                   │
│   └── registry.example.com (컨테이너 이미지 레지스트리)                  │
│        └── Cosign 서명 검증 ◄── Kyverno verify-image-signatures        │
└─────────────────────────────────────────────────────────────────────┘
```

**신뢰 경계(Trust Boundary)**

| 경계 | 설명 |
|------|------|
| 개발자 워크스테이션 ↔ Git | GPG 서명으로 커밋 무결성 보장 |
| Git ↔ CI 파이프라인 | OIDC 토큰 인증, Webhook 시크릿 검증 |
| CI 파이프라인 ↔ SCP | 단기 자격증명 (OIDC), 최소 권한 |
| Argo CD ↔ SKE | Kubernetes ServiceAccount, TLS 상호 인증 |
| Harbor ↔ SKE | Cosign 서명 검증, Kyverno 정책 강제 |

---

## STRIDE 위협 분석

### S — Spoofing (스푸핑·위장)

| # | 위협 | 공격 시나리오 | 심각도 | 대응 구현 | 잔여 위험 |
|---|------|-------------|--------|----------|----------|
| S-01 | Git 커밋 위조 | 서명되지 않은 커밋으로 악성 Terraform 코드 삽입 | 높음 | GPG 서명 필수화 (`CODEOWNERS` + branch protection) | 낮음 — 승인자 GPG 키 탈취 시 위험 |
| S-02 | Argo CD 봇 계정 탈취 | ci-cd-bot 자격증명 탈취 후 임의 배포 | 높음 | OIDC 단기 토큰, Vault 동적 시크릿 90일 로테이션 | 낮음 |
| S-03 | Harbor 이미지 위장 | 악성 이미지를 합법적 태그로 덮어쓰기 | 매우 높음 | Cosign 서명 + SHA256 다이제스트 고정 (`policies/kyverno/restrict-registries.yaml`) | 낮음 — 서명 키 탈취 시 위험 |
| S-04 | Webhook 위장 | 위조된 GitLab Webhook으로 Argo CD 동기화 유발 | 중간 | Webhook Secret 검증, HMAC-SHA256 서명 | 낮음 |
| S-05 | 공급자 위장 (Provider Spoofing) | 악성 Terraform Provider 주입 | 높음 | `.terraform.lock.hcl` 해시 고정, Provider 버전 범위 제한 (`~> 3.1`) | 낮음 |

---

### T — Tampering (변조)

| # | 위협 | 공격 시나리오 | 심각도 | 대응 구현 | 잔여 위험 |
|---|------|-------------|--------|----------|----------|
| T-01 | Terraform 상태 파일 변조 | Object Storage 버킷 직접 수정으로 인프라 drift 유발 | 매우 높음 | `encrypt = true` + Object Storage 버킷 버전 관리 + 불변 잠금 | 낮음 |
| T-02 | Kyverno/OPA 정책 우회 | 정책 파일 직접 수정으로 보안 통제 무력화 | 매우 높음 | 정책 파일 Git 관리, MR 승인 필수, `CODEOWNERS` 보안팀 지정 | 낮음 |
| T-03 | Kubernetes 매니페스트 변조 | Argo CD 동기화 전 매니페스트 중간자 변조 | 높음 | HTTPS TLS 전송 + Argo CD Git Webhook 해시 검증 | 낮음 |
| T-04 | 컨테이너 이미지 레이어 변조 | Harbor 내 이미지 레이어 직접 수정 | 높음 | Cosign 서명 — 레이어 해시 포함 서명 (`policies/kyverno/restrict-registries.yaml`) | 낮음 |
| T-05 | etcd 데이터 변조 | K8s 클러스터 etcd 직접 접근으로 시크릿 변조 | 매우 높음 | etcd 암호화 (`EncryptionConfiguration`), SKE 관리형 etcd | 낮음 |
| T-06 | 드리프트(Drift) 유발 | 콘솔에서 수동으로 SCP 리소스 직접 변경 | 중간 | Argo CD self-heal + 일일 드리프트 탐지 (`.github/workflows/gitops-sync.yaml`) | 중간 — 탐지 후 복구까지 지연 존재 |

---

### R — Repudiation (부인)

| # | 위협 | 공격 시나리오 | 심각도 | 대응 구현 | 잔여 위험 |
|---|------|-------------|--------|----------|----------|
| R-01 | 배포 행위 부인 | "나는 그 변경을 배포하지 않았다"는 주장 | 중간 | Argo CD 감사 로그 + SCP CloudTrail (불변 버킷 보관) | 낮음 |
| R-02 | 인프라 변경 부인 | Terraform apply 실행자 추적 불가 | 중간 | GitLab MR 이력 + CI 파이프라인 실행자 기록 | 낮음 |
| R-03 | 이미지 빌드 출처 부인 | "이 이미지는 내가 빌드하지 않았다" | 높음 | SLSA Provenance (Cosign Attestation) — 빌드 파이프라인 서명 (`https://git.example.com/pipeline`) | 낮음 |
| R-04 | 시크릿 접근 부인 | Vault 시크릿 조회 행위 추적 불가 | 중간 | Vault Audit Log (불변 Object Storage 저장) | 낮음 |

---

### I — Information Disclosure (정보 노출)

| # | 위협 | 공격 시나리오 | 심각도 | 대응 구현 | 잔여 위험 |
|---|------|-------------|--------|----------|----------|
| I-01 | 자격증명 Git 커밋 | `access_key`, `password` 등 평문으로 커밋 | 매우 높음 | pre-commit hooks (gitleaks), `.gitignore` 정책, CLAUDE.md 절대 금지 규칙 | 낮음 |
| I-02 | Terraform 상태 파일 시크릿 노출 | `terraform.tfstate`에 DB 비밀번호 평문 저장 | 높음 | `encrypt = true` + Vault 동적 시크릿 (상태 파일에 실제 값 미포함) | 중간 — 일부 리소스 속성 포함 가능 |
| I-03 | 컨테이너 환경변수 시크릿 | K8s Secret을 환경변수로 노출 | 중간 | External Secrets Operator + Vault Agent Injector — 환경변수 대신 파일 마운트 | 낮음 |
| I-04 | 로그에 시크릿 출력 | CI 파이프라인 로그에 자격증명 노출 | 높음 | CI 로그 마스킹 (`::add-mask::`), `set +x` 적용 | 낮음 |
| I-05 | Kubernetes Secret 평문 | etcd에 Base64 인코딩(암호화 아님)으로 저장 | 높음 | etcd `EncryptionConfiguration` AES-GCM 암호화 | 낮음 |
| I-06 | Harbor 이미지 메타데이터 노출 | 이미지 라벨에 내부 정보 포함 | 낮음 | Harbor 접근 제어 (내부 네트워크 전용) | 낮음 |
| I-07 | 공급망 의존성 취약점 | 취약한 베이스 이미지 또는 패키지 사용 | 높음 | SBOM + Trivy 취약점 스캔 (CI 파이프라인), Harbor 내장 스캐너 | 중간 — 제로데이 취약점 탐지 한계 |

---

### D — Denial of Service (서비스 거부)

| # | 위협 | 공격 시나리오 | 심각도 | 대응 구현 | 잔여 위험 |
|---|------|-------------|--------|----------|----------|
| D-01 | Argo CD 동기화 폭주 | 대량의 Webhook 이벤트로 Argo CD 과부하 | 중간 | Argo CD Rate Limit + 리소스 제한 (CPU/Memory) | 낮음 |
| D-02 | CI 파이프라인 리소스 소진 | 악성 PR로 무한 루프 파이프라인 실행 | 중간 | 파이프라인 타임아웃 설정, 동시 실행 제한 | 낮음 |
| D-03 | Harbor 스토리지 소진 | 대량 이미지 푸시로 레지스트리 스토리지 고갈 | 중간 | Harbor 프로젝트별 스토리지 쿼터, 이미지 보관 정책 | 낮음 |
| D-04 | K8s API 서버 과부하 | 대량 Pod 생성 요청 | 높음 | `policies/kyverno/resource-limits.yaml` — CPU/Memory 제한 강제 | 낮음 |
| D-05 | 상태 파일 잠금 교착 | tofu apply 비정상 종료로 state lock 유지 | 낮음 | DynamoDB 상태 잠금 자동 해제 (900초 타임아웃) | 낮음 |

---

### E — Elevation of Privilege (권한 상승)

| # | 위협 | 공격 시나리오 | 심각도 | 대응 구현 | 잔여 위험 |
|---|------|-------------|--------|----------|----------|
| E-01 | 컨테이너 탈출 | 특권 컨테이너에서 호스트 노드 접근 | 매우 높음 | `policies/kyverno/require-run-as-nonroot.yaml` + OPA `[SCP-SEC-003]` | 낮음 |
| E-02 | K8s RBAC 권한 상승 | ClusterRole 과도한 권한 부여 → 클러스터 전체 제어 | 매우 높음 | 최소 권한 원칙 RBAC, 분기별 검토 (`docs/security-requirements/audit/`) | 낮음 |
| E-03 | Argo CD → K8s admin | Argo CD ServiceAccount 탈취 시 전 클러스터 제어 | 높음 | Argo CD SA 최소 권한, 앱별 Namespace 격리 | 낮음 |
| E-04 | 위험한 Linux Capability | `SYS_ADMIN`, `NET_ADMIN` 등 capability 악용 | 높음 | OPA `[SCP-SEC-008]` — 위험 capability 차단 (`policies/opa/security.rego`) | 낮음 |
| E-05 | 호스트 네임스페이스 악용 | `hostPID`, `hostNetwork` 설정으로 노드 접근 | 높음 | OPA `[SCP-SEC-006]`, `[SCP-SEC-007]` — 미승인 호스트 NS 차단 | 낮음 |
| E-06 | Vault 토큰 권한 상승 | 낮은 권한 토큰으로 상위 경로 접근 | 높음 | Vault 정책 최소 권한, 경로 기반 접근 제어 | 낮음 |
| E-07 | Terraform 상태 조작 → 권한 상승 | 상태 파일 변조로 IAM 역할 확대 | 매우 높음 | 상태 파일 암호화 + 불변 버킷 + 변경 감사 | 낮음 |

---

## 추가 위협 시나리오

### A — 공급망 공격 (Supply Chain Attack)

| # | 위협 | 공격 시나리오 | 심각도 | 대응 구현 |
|---|------|-------------|--------|----------|
| SC-01 | 악성 Terraform Provider | 공식 레지스트리 Provider에 백도어 삽입 | 매우 높음 | `.terraform.lock.hcl` SHA256 해시 고정 (`environments/.terraform.lock.hcl`) |
| SC-02 | 오픈소스 의존성 오염 (Dependency Confusion) | 내부 패키지명과 동일한 악성 공개 패키지 | 높음 | 내부 패키지 레지스트리 우선 설정, Harbor 프록시 캐시 |
| SC-03 | CI/CD 파이프라인 액션 변조 | GitHub Actions 써드파티 Action 악성 버전 | 높음 | Actions 버전 SHA 고정, 내부 미러 Actions 사용 |
| SC-04 | 베이스 이미지 공급망 오염 | `FROM` 베이스 이미지에 악성 코드 삽입 | 높음 | Harbor 내부 승인 베이스 이미지만 사용, 주기적 재빌드 |

### B — 드리프트 및 구성 오류

| # | 위협 | 공격 시나리오 | 심각도 | 대응 구현 |
|---|------|-------------|--------|----------|
| DR-01 | 수동 콘솔 변경 누적 | 운영 중 SCP 콘솔 직접 변경 → Git과 불일치 | 중간 | Argo CD self-heal + 일일 드리프트 탐지 워크플로우 |
| DR-02 | 미승인 K8s 리소스 생성 | 클러스터에 직접 `kubectl apply` 로 임시 리소스 생성 | 중간 | Argo CD `prune: true` — Git에 없는 리소스 자동 삭제 |
| DR-03 | Terraform 변수 오버라이드 | `-var` 플래그로 보안 설정 무력화 | 높음 | CI에서만 apply 실행, 직접 실행 시 감사 로그 기록 |

---

## 위협 대응 구현 파일 색인

| 위협 카테고리 | 구현 파일 |
|-------------|---------|
| 이미지 레지스트리 통제 | `policies/kyverno/restrict-registries.yaml` |
| 컨테이너 보안 (non-root, 읽기전용 fs) | `policies/kyverno/require-run-as-nonroot.yaml`, `policies/kyverno/require-readonly-rootfs.yaml` |
| 특권 컨테이너 / Capability 차단 | `policies/opa/security.rego` (SCP-SEC-003, 008) |
| 호스트 네임스페이스 차단 | `policies/opa/security.rego` (SCP-SEC-006, 007) |
| 데이터 주권 / 리전 강제 | `policies/opa/data-sovereignty.rego` |
| 네트워크 정책 강제 | `policies/kyverno/require-network-policy.yaml` |
| 리소스 제한 강제 | `policies/kyverno/resource-limits.yaml` |
| Terraform Provider 검증 | `environments/.terraform.lock.hcl`, `policies/conftest/terraform/` |
| 드리프트 탐지 | `.github/workflows/gitops-sync.yaml` |
| 이미지 서명 검증 | `policies/kyverno/restrict-registries.yaml` (verify-image-signatures) |
| 자격증명 침해 대응 | `docs/security-requirements/incident-response/credential-breach-playbook.md` |

---

## 잔여 위험 요약

| 잔여 위험 | 위험도 | 수용 판단 | 추가 완화 방안 |
|----------|--------|----------|--------------|
| 승인자 GPG 키 탈취 | 낮음 | 수용 | 하드웨어 보안 키(YubiKey) 도입 권장 |
| 상태 파일 일부 시크릿 포함 | 중간 | 조건부 수용 | Vault 동적 시크릿 전환 확대 |
| 제로데이 취약점 | 중간 | 수용 | Harbor 일일 취약점 스캔 + 신속 패치 절차 |
| 드리프트 탐지 후 복구 지연 | 중간 | 수용 | Argo CD self-heal 범위 확대 검토 |

---

## 관련 문서

| 문서 | 설명 |
|------|------|
| `docs/security-requirements/supply-chain/image-signing-policy.md` | 이미지 서명 정책 상세 |
| `docs/security-requirements/access-control/rbac-matrix.md` | 접근 권한 매트릭스 |
| `docs/security-requirements/incident-response/credential-breach-playbook.md` | 자격증명 침해 대응 플레이북 |
| `docs/security-requirements/audit/pentest-plan.md` | 침투 테스트 계획 |
| `policies/opa/security_test.rego` | OPA 보안 정책 단위 테스트 |
