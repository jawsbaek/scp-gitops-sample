<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-02 | Updated: 2026-04-02 -->

# cluster-services

## Purpose

SCP SKE 클러스터에 배포되는 플랫폼 공통 서비스 모음입니다.
Argo CD `services-applicationset`이 이 디렉토리를 스캔하여 각 하위 디렉토리를 독립적인 `svc-{이름}` Application으로 자동 배포합니다.
개발/스테이징/프로덕션 환경별로 자동 또는 수동 동기화됩니다.

## Key Files

| 파일 | 설명 |
|------|------|
| `README.md` | 클러스터 서비스 전체 개요 및 배포 순서 안내 |
| `AGENTS.md` | 이 파일 |

## For AI Agents

### Working In This Directory

1. **서비스 추가**: 새로운 cluster-service를 추가할 때는 다음 구조를 따릅니다.
   - 디렉토리 생성: `cluster-services/{service-name}/`
   - Kustomization 또는 Helm 기반 배포 파일 작성
   - ArgoCD Application 정의 (필요 시 sync-wave 주석 포함)
   - README.md 및 AGENTS.md 작성

2. **환경별 관리**: 각 서비스는 환경별 values 파일을 가질 수 있습니다.
   - `helm-values.yaml` — dev/staging 공통
   - `helm-values-{env}.yaml` — 환경별 오버라이드

3. **보안 정책 준수**:
   - 모든 이미지: `harbor.scp.internal` 전용
   - Pod SecurityContext 필수: `runAsNonRoot: true`, `readOnlyRootFilesystem: true`
   - 환경 변수로 자격증명 주입 (하드코딩 금지)

### Common Patterns

**Sync Wave 기본값**:
- Wave -5: OpenBao (시크릿 관리 기반)
- Wave -2: CNPG Operator (DB 설치 기반)
- Wave 0: 일반 서비스 (기본값)
- Wave 5: 애플리케이션 배포

**환경별 동기화**:
```yaml
# dev/staging: 자동 동기화
syncPolicy:
  automated:
    prune: true
    selfHeal: true

# prod: 수동 승인 필수
syncPolicy:
  syncOptions:
    - CreateNamespace=true
```

## Dependencies

### Internal

- **namespaces**: 모든 서비스의 배포 대상 네임스페이스 (사전 생성 필수)
- **cert-manager**: TLS 인증서 발급 (argocd, openbao, service-mesh 등)
- **network-policies**: 서비스 간 통신 제어 (Zero-Trust)
- **rbac**: 클러스터 접근 제어

### External

- **SCP SKE**: 클러스터 인프라 (StorageClass, 노드 풀, 테인트/레이블)
- **SCP Object Storage**: Terraform 상태 저장, 백업 저장소
- **Harbor**: 컨테이너 이미지 레지스트리
- **SCP KMS**: OpenBao 자동 언실
- **SCP IAM**: RBAC 주체 매핑

## Service Categories

### 핵심 인프라 (Core Infrastructure)
- `openbao/` — 시크릿 관리
- `cnpg/`, `cnpg-clusters/` — PostgreSQL 클러스터
- `argocd/` — GitOps 컨트롤 플레인

### 보안 및 접근 제어
- `rbac/` — 역할 기반 접근 제어
- `secrets/` — ExternalSecrets Operator
- `cert-manager/` — TLS 인증서 자동화

### 네트워킹
- `service-mesh/` — Istio (mTLS, 트래픽 관리)
- `network-policies/` — Kubernetes NetworkPolicy
- `coredns/` — DNS 커스터마이징

### 모니터링 및 옵저버빌리티
- `monitoring/` — SigNoz (메트릭, 트레이스, 로그)

### 스토리지
- `storage/` — StorageClass 및 VolumeSnapshotClass
- `registry-mirror/` — Harbor 이미지 미러링

### 배포 및 자동화
- `argo-rollouts/` — 점진적 배포 전략 (Canary, Blue-Green)
- `argocd-image-updater/` — 자동 이미지 업데이트

## Common Issues & Solutions

**ArgoCD 배포 순서 오류**
- Sync wave 주석 확인 및 의존성 검증
- `kubectl describe application {name} -n argocd` 로 상태 확인

**외부 레지스트리 접근 오류**
- 모든 이미지가 `harbor.scp.internal`인지 확인
- Registry mirror 설정 (coredns + registry-mirror) 검증

**권한 오류 (Forbidden)**
- RBAC 설정 검증: `kubectl auth can-i <verb> <resource>`
- ArgoCD ServiceAccount 권한 확인

**네트워크 연결 실패**
- NetworkPolicy 및 Istio AuthorizationPolicy 규칙 확인
- DNS 해석 테스트: `nslookup {service-name}`
