# 보안 아키텍처

> SCP GitOps 인프라의 정책 계층, 인증/인가, 암호화, 시크릿 관리 전체 설계

---

## 목차

1. [보안 설계 원칙](#1-보안-설계-원칙)
2. [정책 계층 아키텍처](#2-정책-계층-아키텍처)
3. [인증 및 인가](#3-인증-및-인가)
4. [시크릿 관리](#4-시크릿-관리)
5. [암호화 전략](#5-암호화-전략)
6. [공급망 보안](#6-공급망-보안)
7. [감사 및 컴플라이언스](#7-감사-및-컴플라이언스)

---

## 1. 보안 설계 원칙

```mermaid
mindmap
    root((SCP GitOps<br/>보안 원칙))
        최소 권한
            서비스 계정 별도 IAM 역할
            네임스페이스별 RBAC
            Bastion 경유 접근만 허용
        심층 방어
            Layer 1: IaC 사전 검증
            Layer 2: Admission 런타임 제어
            Layer 3: 네트워크 정책
            Layer 4: 서비스 메시 mTLS
        제로 트러스트
            서비스 간 인증서 기반 인증
            Istio Ambient mTLS
            OpenBao 동적 자격증명
        자주권 보호
            리전: kr-west1 kr-east1만
            이미지: registry.example.com만
            상태파일: SCP Object Storage
```

---

## 2. 정책 계층 아키텍처

보안 정책은 **3개 레이어**에 걸쳐 적용됩니다. 각 레이어는 독립적으로 동작하여 다른 레이어가 우회되더라도 방어가 유지됩니다.

```mermaid
flowchart TD
    DEV3["개발자 코드 변경"]

    subgraph L1_SEC["Layer 1: IaC 사전 검증 (CI/CD)"]
        direction LR
        CHECKOV2["Checkov<br/>암호화·퍼블릭 노출 검사"]
        TFSEC["tfsec<br/>보안 모범 사례"]
        OPA3["OPA + Conftest<br/>리전·태그·보안 정책"]
        CHECKOV2 & TFSEC & OPA3
    end

    subgraph L2_SEC["Layer 2: 런타임 Admission (Kyverno)"]
        direction LR
        K_SEC["보안 컨텍스트<br/>runAsNonRoot, readOnly"]
        K_IMG["이미지 레지스트리<br/>registry.example.com만"]
        K_RES["리소스 제한<br/>request/limit 필수"]
        K_PRIV["특권 컨테이너<br/>privileged: true 금지"]
        K_SEC & K_IMG & K_RES & K_PRIV
    end

    subgraph L3_SEC["Layer 3: 런타임 네트워크 (Istio + NetworkPolicy)"]
        direction LR
        MTLS["Istio mTLS<br/>서비스 간 암호화"]
        NETPOL["K8s NetworkPolicy<br/>네임스페이스 격리"]
        MTLS & NETPOL
    end

    DEV3 --> L1_SEC -->|"IaC 통과 시만 병합"| L2_SEC -->|"Admission 통과 시만 배포"| L3_SEC
    L1_SEC -->|"정책 위반"| BLOCK2["PR 차단 — Merge 불가"]
    L2_SEC -->|"Admission 거부"| BLOCK3["Pod 생성 차단"]
```

### Kyverno ClusterPolicy 목록 (10개)

| 정책명 | 모드 | 검사 항목 |
|--------|------|-----------|
| `require-security-context` | Enforce | `runAsNonRoot`, `readOnlyRootFilesystem`, `allowPrivilegeEscalation: false` |
| `restrict-privileged` | Enforce | `privileged: true` 컨테이너 금지 |
| `restrict-registries` | Audit | `registry.example.com` 외 레지스트리 감사 |
| `require-resource-limits` | Enforce | CPU/메모리 request/limit 필수 |
| `require-labels` | Enforce | `environment`, `team`, `managed-by` 태그 필수 |
| `restrict-privilege-escalation` | Enforce | `allowPrivilegeEscalation: false` 강제 |
| `restrict-host-namespaces` | Enforce | hostPID, hostIPC, hostNetwork 금지 |
| `restrict-volume-types` | Enforce | 허용된 볼륨 타입만 사용 |
| `add-network-policy` | Generate | 네임스페이스 생성 시 NetworkPolicy 자동 추가 |
| `restrict-latest-tag` | Enforce | `latest` 이미지 태그 금지 |

### OPA/Conftest 정책 (Terraform 플랜 단계)

| 정책 파일 | 검사 항목 |
|-----------|-----------|
| `region.rego` | `kr-west1`, `kr-east1` 이외 리전 금지 |
| `tags.rego` | `environment`, `team`, `managed-by` 태그 필수 |
| `security.rego` | 암호화 설정, 퍼블릭 버킷 금지, 특권 컨테이너 금지 |

---

## 3. 인증 및 인가

### 3.1 SCP API 인증 (HMAC 서명)

```mermaid
sequenceDiagram
    participant TF2 as OpenTofu
    participant PROVIDER as samsungcloudplatformv2 Provider
    participant IAM2 as SCP IAM
    participant API as SCP API

    Note over TF2,PROVIDER: 자격증명: ~/.scpconf 또는 환경변수<br/>(코드 하드코딩 절대 금지)
    TF2->>PROVIDER: API 호출 요청
    PROVIDER->>PROVIDER: HMAC-SHA256 서명 생성<br/>(Access Key + Secret Key)
    PROVIDER->>IAM2: 서명된 요청
    IAM2->>IAM2: 서명 검증
    IAM2-->>PROVIDER: 임시 토큰 발급
    PROVIDER->>API: 리소스 작업
    API-->>TF2: 결과 반환

    Note over TF2,PROVIDER: account_id 설정 금지<br/>— HMAC 방식에서 모든 API 401 반환
```

### 3.2 Kubernetes RBAC

```mermaid
graph TD
    subgraph RBAC["K8s RBAC 구조"]
        subgraph CLUSTER_ADMIN["ClusterRole: cluster-admin"]
            ARGO_SA["Argo CD Service Account<br/>(gitops-control-plane 네임스페이스)"]
        end

        subgraph NS_ADMIN["Role: namespace-admin (네임스페이스별)"]
            DEV_SA["개발자 Service Account"]
        end

        subgraph NS_RO["Role: namespace-reader (네임스페이스별)"]
            MON_SA["모니터링 Service Account<br/>(SigNoz, Prometheus)"]
        end

        subgraph READONLY["ClusterRole: readonly"]
            AUDIT_SA["감사 Service Account"]
        end
    end

    subgraph BINDING["RoleBinding / ClusterRoleBinding"]
        CB1["Argo CD → cluster-admin"]
        RB1["개발자 → namespace-admin (해당 NS만)"]
        RB2["SigNoz → namespace-reader"]
        CB2["감사 계정 → readonly"]
    end
```

### 3.3 Argo CD 접근 제어

| 역할 | 권한 | 대상 |
|------|------|------|
| `admin` | 전체 앱 관리 | 플랫폼 팀 |
| `developer` | 앱 동기화 · 로그 조회 | 개발팀 |
| `readonly` | 상태 조회만 | 외부 감사 |

---

## 4. 시크릿 관리

### 4.1 OpenBao (Vault 호환) 아키텍처

```mermaid
graph TD
    subgraph OPENBAO["OpenBao (Vault 호환)"]
        AUTH_K8S["Kubernetes Auth Method<br/>Service Account 기반 인증"]
        KV["KV Secrets Engine v2<br/>정적 시크릿"]
        DB_ENG["Database Secrets Engine<br/>EPAS 동적 자격증명"]
        PKI["PKI Secrets Engine<br/>내부 CA"]
    end

    subgraph ESO["External Secrets Operator"]
        ES_STORE["SecretStore<br/>OpenBao 연결 설정"]
        ES_OBJ["ExternalSecret<br/>동기화 규칙 정의"]
    end

    subgraph K8S_SEC["Kubernetes Secrets"]
        K_SEC2["K8s Secret<br/>(자동 생성/갱신)"]
    end

    subgraph APP4["애플리케이션"]
        POD2["Pod<br/>환경변수 / 볼륨 마운트"]
    end

    AUTH_K8S -->|"인증"| KV & DB_ENG & PKI
    KV --> ES_STORE --> ES_OBJ --> K_SEC2 --> POD2
    DB_ENG -->|"동적 자격증명 (TTL 1h)"| POD2
    PKI -->|"TLS 인증서"| POD2
```

### 4.2 시크릿 종류별 관리 방법

| 시크릿 종류 | 저장 위치 | 갱신 주기 | 접근 방법 |
|------------|----------|-----------|-----------|
| DB 자격증명 | OpenBao Database Engine | 자동 (TTL 1시간) | 동적 생성 |
| API 키 | OpenBao KV v2 | 수동 (분기별) | ExternalSecret |
| TLS 인증서 | cert-manager / OpenBao PKI | 자동 (만료 30일 전) | K8s Secret |
| IaC 자격증명 | `~/.scpconf` / 환경변수 | 수동 | CI/CD Secret |
| ArgoCD 레포 자격증명 | Argo CD 내부 | 수동 | Argo CD Secret |

### 4.3 금지 항목

```
절대 금지:
- Git 저장소에 시크릿 값 커밋
- Kubernetes Secret을 base64 인코딩만 하여 GitOps 소스에 저장
- .env, *.key, *.pem, credentials* 파일을 저장소에 포함
- IaC 코드에 access_key, secret_key 하드코딩
```

---

## 5. 암호화 전략

### 5.1 저장 데이터 암호화 (Encryption at Rest)

```mermaid
graph TD
    subgraph STORAGE["저장소별 암호화"]
        TF_STATE["tfstate 파일<br/>SCP Object Storage<br/>AES256 (sse_algorithm)"]
        ETCD["K8s etcd<br/>SCP SKE 관리형 암호화"]
        OPENBAO2["OpenBao 스토리지<br/>Shamir Secret Sharing<br/>Unseal Key 분리 보관"]
        EPAS2["EPAS (PostgreSQL)<br/>SCP DBaaS 암호화"]
        PVC["PersistentVolume<br/>SCP Block Storage 암호화"]
    end
```

### 5.2 전송 데이터 암호화 (Encryption in Transit)

| 통신 경로 | 프로토콜 | 인증서 관리 |
|-----------|----------|------------|
| 사용자 → Ingress | TLS 1.3 | cert-manager (자동 갱신) |
| Pod → Pod (같은 클러스터) | Istio mTLS | Istio 자동 관리 |
| Argo CD → GitLab | TLS + SSH | Argo CD 내부 |
| OpenTofu → SCP API | TLS 1.3 + HMAC | SCP IAM |
| K8s 노드 → OpenBao | TLS + K8s SA Token | cert-manager |

### 5.3 Istio Ambient Mesh mTLS

```mermaid
sequenceDiagram
    participant SVC_A as Service A (Pod)
    participant ZTUNNEL_A as ztunnel (노드 A)
    participant ZTUNNEL_B as ztunnel (노드 B)
    participant SVC_B as Service B (Pod)

    Note over ZTUNNEL_A,ZTUNNEL_B: Istio Ambient — Sidecar 없음
    Note over ZTUNNEL_A,ZTUNNEL_B: 노드 레벨 ztunnel이 mTLS 처리

    SVC_A->>ZTUNNEL_A: 일반 트래픽
    ZTUNNEL_A->>ZTUNNEL_B: HBONE 터널 (mTLS 암호화)
    ZTUNNEL_B->>SVC_B: 일반 트래픽
```

---

## 6. 공급망 보안

### 6.1 컨테이너 이미지 보안

```mermaid
graph LR
    SRC3["소스 코드<br/>(GitLab)"]
    BUILD["CI 빌드<br/>(GitLab CI)"]
    SCAN["Trivy 취약점 스캔<br/>CRITICAL 차단"]
    HARBOR["registry.example.com<br/>내부 레지스트리"]
    SIGN["Cosign 이미지 서명<br/>(계획)"]
    KYVERNO3["Kyverno<br/>레지스트리 검증"]
    POD3["Pod 실행"]

    SRC3 --> BUILD --> SCAN -->|"취약점 없음"| HARBOR
    HARBOR --> SIGN --> KYVERNO3 -->|"registry.example.com 확인"| POD3
    SCAN -->|"CRITICAL 발견"| FAIL["빌드 실패"]
```

### 6.2 Helm 차트 보안

| 항목 | 정책 |
|------|------|
| 차트 출처 | `registry.example.com` OCI 레지스트리만 |
| 외부 Helm 리포지토리 | 금지 (공급망 보안) |
| 차트 버전 | 고정 버전 명시 필수 (`latest` 금지) |
| 검증 | `helm lint` + `helm template` 후 Conftest |

### 6.3 허용 레지스트리

```
허용:
  registry.example.com          # SCP 내부 Harbor
  service.example.internal        # SCP 공식 레지스트리

금지:
  docker.io                    # 외부 Docker Hub
  ghcr.io                      # GitHub Container Registry
  quay.io                      # Red Hat Quay
  gcr.io / registry.k8s.io    # (단, K8s 시스템 이미지는 예외 처리)
```

---

## 7. 감사 및 컴플라이언스

### 7.1 감사 로그 수집 경로

```mermaid
graph TD
    subgraph SOURCES["감사 이벤트 출처"]
        K8S_AUDIT["K8s API Server<br/>감사 로그"]
        ARGO_AUDIT["Argo CD<br/>배포 이벤트"]
        OPENBAO_AUDIT["OpenBao<br/>시크릿 접근 로그"]
        KYVERNO_AUDIT["Kyverno<br/>정책 위반 이벤트"]
    end

    subgraph COLLECT["수집"]
        FLUENTBIT["Fluent Bit<br/>로그 수집 에이전트"]
    end

    subgraph STORE["저장 및 분석"]
        SIGNOZ4["SigNoz<br/>(ClickHouse 기반)"]
        OBJ2["SCP Object Storage<br/>장기 보관 (90일+)"]
    end

    SOURCES --> FLUENTBIT --> SIGNOZ4 & OBJ2
```

### 7.2 컴플라이언스 체크리스트

IaC 변경 시 아래 항목을 반드시 확인합니다.

| 항목 | 확인 방법 | 자동화 여부 |
|------|-----------|------------|
| SCP Provider v2 사용 | `checkov` | 자동 |
| 자격증명 하드코딩 없음 | `git-secrets` / PR 리뷰 | 부분 자동 |
| 상태 파일 암호화 (`encrypt = true`) | `checkov` | 자동 |
| 허용 리전만 사용 (kr-west1, kr-east1) | `conftest region.rego` | 자동 |
| 이미지: registry.example.com | `kyverno restrict-registries` | 자동 |
| Pod SecurityContext 설정 | `kyverno require-security-context` | 자동 |
| 필수 태그 (`environment`, `team`, `managed-by`) | `conftest tags.rego` | 자동 |
| prod 리소스 `prevent_destroy = true` | PR 리뷰 | 수동 |

### 7.3 보안 이슈 대응 절차

```mermaid
flowchart TD
    DETECT["이슈 감지<br/>(모니터링 알림 / 수동 발견)"]
    ASSESS["영향 범위 평가"]
    ISOLATE["격리 조치<br/>Kyverno 정책 즉시 강화"]
    FIX["수정 코드 작성<br/>feature/* 브랜치"]
    TEST["보안 테스트<br/>OPA 단위 테스트 + Kyverno 검증"]
    DEPLOY["긴급 배포<br/>PR 패스트트랙 → main"]
    POST["사후 분석<br/>근본 원인 문서화"]

    DETECT --> ASSESS --> ISOLATE --> FIX --> TEST --> DEPLOY --> POST
```

---

## 관련 문서

- [docs/SECURITY.md](../SECURITY.md) — 보안 정책 상세 체크리스트
- [network-topology.md](./network-topology.md) — 네트워크 보안 경계
- [gitops-flow.md](./gitops-flow.md) — CI/CD 보안 게이트
- [policies/opa/](../../policies/opa/) — OPA Rego 정책 소스
- [policies/kyverno/](../../policies/kyverno/) — Kyverno ClusterPolicy 소스
