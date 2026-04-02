# Cluster Services

SCP SKE 클러스터에 배포되는 플랫폼 공통 서비스 모음입니다.
Argo CD `services-applicationset`이 이 디렉토리를 스캔하여 각 하위 디렉토리를 독립적인 `svc-{이름}` Application으로 자동 배포합니다.

## 개요

각 서비스는 독립된 디렉토리로 구성되며, Kustomization 또는 Helm 기반 배포를 지원합니다.
ArgoCD `services-applicationset`이 `cluster-services/*` 디렉토리를 Git Generator로 스캔하여 각 하위 디렉토리를 독립적인 Application으로 자동 생성합니다.
dev/staging/prod 환경별로 자동 또는 수동 동기화됩니다.

## 컴포넌트 구조

### 핵심 인프라 (Core Infrastructure)

#### OpenBao (`openbao/`)
- **역할**: HA 시크릿 및 암호 관리
- **Sync Wave**: `-5` (가장 높은 우선순위)
- **특징**:
  - dev/staging: 자동 동기화
  - prod: 수동 승인 후 동기화
  - Kubernetes auth 메서드 활성화
  - 환경별 Helm values 별도 관리

#### CNPG - CloudNativePG (`cnpg/`, `cnpg-clusters/`)
- **역할**: PostgreSQL HA 클러스터 및 오퍼레이터
- **Sync Wave**: `-2` (OpenBao 이후, 앱 배포 이전)
- **구성**:
  - `cnpg/`: CloudNativePG Helm 오퍼레이터
  - `cnpg-clusters/`: 환경별 DB 클러스터 인스턴스

#### ArgoCD (`argocd/`)
- **역할**: GitOps 오케스트레이션 엔진
- **특징**:
  - 초기 저장소(repositories) 설정
  - OCI Helm 레지스트리 인증
  - ArgoCD Image Updater와 연동

#### ArgoCD Image Updater (`argocd-image-updater/`)
- **역할**: 컨테이너 이미지 자동 업데이트
- **설정**: Harbor 레지스트리 통합

### 보안 및 접근 제어

#### OpenBao Auth (in `openbao/`)
- **역할**: Kubernetes 워크로드 인증 (Vault Auth Method)
- **파일**: `vault-auth-k8s.yaml`
- **용도**: Pod → OpenBao 인증 토큰 획득

#### RBAC (`rbac/`)
- **역할**: 쿠버네티스 역할 기반 접근 제어
- **구성**:
  - Cluster Roles (platform-admin, developer 등)
  - Service Accounts (팀별, 시스템)
  - Role Bindings (dev-team, staging-team, prod-team)

#### Secrets (`secrets/`)
- **역할**: External Secrets Operator (ESO) 통합
- **기능**:
  - OpenBao와 동기화
  - Kubernetes Secret 자동 생성/갱신
- **파일**:
  - `cluster-secret-store.yaml`: SecretStore CRD
  - `external-secrets-config.yaml`: 동기화 규칙

#### Cert-Manager (`cert-manager/`)
- **역할**: TLS 인증서 자동 발급 및 갱신
- **발급자**: Self-signed, Let's Encrypt (필요 시)

### 네트워킹

#### Service Mesh (`service-mesh/`)
- **역할**: Istio 기반 트래픽 관리 및 보안
- **구성**: VirtualService, DestinationRule, Gateway 등

#### Network Policies (`network-policies/`)
- **역할**: 쿠버네티스 네트워크 정책 (마이크로세그먼테이션)
- **구성**: 네임스페이스 간 트래픽 제어

#### Logging (`logging/`)
- **역할**: 로그 수집 및 분석
- **스택**: Fluent Bit / Fluentd + Elasticsearch + Kibana (선택적)

### 스토리지 및 저장소

#### Storage (`storage/`)
- **역할**: StorageClass 및 PVC 정책
- **프로비저너**: SCP BlockStorage CSI, NFS 서브디렉토리

#### Registry Mirror (`registry-mirror/`)
- **역할**: Harbor 이미지 레지스트리 미러링
- **용도**: 외부 이미지 캐싱 (air-gap 환경)

#### Object Storage (via `modules/object-storage`)
- **역할**: S3 호환 저장소 (SCP Object Storage)
- **사용처**: Terraform 상태, ArgoCD 백업, 로그 저장소

### 기타 인프라

#### Namespaces (`namespaces/`)
- **역할**: 클러스터 네임스페이스 및 레이블 정의
- **구성**: 시스템, 애플리케이션 네임스페이스

#### CoreDNS (`coredns/`)
- **역할**: 클러스터 내부 DNS 및 외부 DNS 포워딩
- **설정**: SCP 내부 DNS, Harbor/GitLab IP 매핑

#### Monitoring (`monitoring/`)
- **역할**: Prometheus, Grafana 기반 메트릭 수집 및 시각화
- **구성**: ServiceMonitor, PrometheusRule 등

#### Argo Rollouts (`argo-rollouts/`)
- **역할**: 고급 배포 전략 (Canary, Blue-Green)
- **용도**: 프로덕션 무중단 배포

## 배포 순서 (Sync Wave)

ArgoCD는 sync-wave 주석으로 배포 순서를 제어합니다.

```
Wave -5: OpenBao (시크릿 관리 기반)
Wave -2: CNPG 오퍼레이터 (DB 설치 기반)
Wave  0: 일반 서비스 (Registry Mirror, Namespaces 등)
Wave  5: 애플리케이션 배포 (일반)
```

## 환경별 배포 전략

### Dev / Staging
- **동기화**: 자동 (Commit 감지 시)
- **치유**: 자동 (Drift 감지 시)
- **승인**: 불필요

### Prod
- **동기화**: 수동 (관리자 승인 필수)
- **치유**: 수동
- **승인**: ArgoCD UI / CLI에서 명시적 승인

## 새 컴포넌트 추가 방법

### 1. 디렉토리 구조 생성

```bash
mkdir -p cluster-services/my-service/{base,overlays}
```

### 2. Kustomization 설정

**base/kustomization.yaml**:
```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: my-namespace
resources:
  - deployment.yaml
  - service.yaml
```

**overlays/{dev,staging,prod}/kustomization.yaml**:
```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
bases:
  - ../../base
replicas:
  - name: my-service
    count: 1  # 환경별 조정
```

### 3. ArgoCD Application 생성

**argocd-application.yaml**:
```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: my-service-dev
  namespace: argocd
  annotations:
    argocd.argoproj.io/sync-wave: "0"
spec:
  project: default
  source:
    repoURL: https://git.example.com/platform/cluster-manifests.git
    targetRevision: main
    path: cluster-services/my-service/overlays/dev
  destination:
    server: https://kubernetes.default.svc
    namespace: my-namespace
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
```

### 4. 검증

```bash
# Kustomization 검증
kustomize build cluster-services/my-service/overlays/dev

# ArgoCD에 적용
kubectl apply -f cluster-services/my-service/argocd-application.yaml
```

## 일반 작업

### 컴포넌트 상태 확인

```bash
# ArgoCD Application 목록
kubectl get applications -n argocd

# 특정 애플리케이션 상태
kubectl describe application my-service-dev -n argocd

# 동기화 상태
argocd app get my-service-dev
```

### 수동 동기화 (Prod)

```bash
# ArgoCD CLI
argocd app sync my-service-prod

# ArgoCD UI
# https://service.example.internal → Applications → my-service-prod → Sync
```

### 이미지 업데이트

```bash
# ArgoCD Image Updater가 자동으로 감지하지 않으면 수동 업데이트
kubectl patch application my-service-dev -n argocd \
  -p '{"spec":{"source":{"kustomize":{"images":["registry.example.com/my-service:v1.2.3"]}}}}' \
  --type merge
```

## 보안 정책

모든 컴포넌트는 다음을 준수해야 합니다:

- **이미지**: `registry.example.com/*` 전용 (외부 레지스트리 금지)
- **이미지 태그**: 버전 명시 (latest 금지)
- **Pod SecurityContext**:
  ```yaml
  securityContext:
    runAsNonRoot: true
    readOnlyRootFilesystem: true
    allowPrivilegeEscalation: false
  ```
- **Network Policy**: 명시적 인그레스/이그레스 정의 필수
- **리소스 제한**: CPU/메모리 요청 및 제한 필수
- **필수 레이블**: `environment`, `team`, `managed-by`

## 트러블슈팅

### ArgoCD 동기화 실패

```bash
# 로그 확인
kubectl logs -n argocd deployment/argocd-application-controller

# Application 상태 확인
argocd app get my-service-prod --refresh
```

### OpenBao 시크릿 미동기

```bash
# External Secrets Operator 로그
kubectl logs -n external-secrets deployment/external-secrets

# SecretStore 연결 확인
kubectl describe secretstore cluster-secret-store -n external-secrets
```

### CNPG 클러스터 헬스 확인

```bash
# 클러스터 상태
kubectl get cluster -n cnpg-system

# 파드 상태
kubectl get pods -n cnpg-system
```

## 참고 자료

- [Kustomize 공식 문서](https://kustomize.io/)
- [ArgoCD 공식 문서](https://argo-cd.readthedocs.io/)
- [OpenBao 공식 문서](https://openbao.org/)
- [CloudNativePG 공식 문서](https://cloudnative-pg.io/)
