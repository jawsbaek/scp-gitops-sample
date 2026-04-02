# iTop

IT 운영 관리 포털(ITSM/CMDB)입니다.
PHP 기반 웹 애플리케이션으로, IT 서비스 관리·구성 관리 데이터베이스(CMDB)·변경 관리 기능을 제공합니다.

## 역할

- **ITSM**: 인시던트·문제·변경 요청 관리
- **CMDB**: 인프라 구성 항목(CI) 추적 및 관계 시각화
- **서비스 카탈로그**: 내부 IT 서비스 요청 처리

## 디렉토리 구조

```
itop/
├── base/
│   ├── kustomization.yaml     # 리소스 목록·공통 레이블
│   ├── deployment.yaml        # iTop PHP 웹 서버 (포트 80)
│   ├── service.yaml           # ClusterIP 서비스
│   ├── configmap.yaml         # DB 호스트·포트·이름 설정
│   ├── external-secret.yaml   # DB 자격증명 (Vault 연동)
│   └── networkpolicy.yaml     # 네트워크 격리 정책
└── overlays/
    └── dev/
        └── kustomization.yaml
```

## 의존 서비스

| 서비스 | 목적 | 연결 방식 |
|--------|------|----------|
| MySQL / MariaDB | iTop 데이터 저장소 | `configmap.yaml`의 `db_host` |
| Vault (via ESO) | DB 자격증명 주입 | `cluster-secret-store` (ClusterSecretStore) |

> iTop은 MySQL/MariaDB를 필요로 합니다. SCP DBaaS 또는 클러스터 내 MariaDB를 사용합니다.

## 이미지

| 항목 | 값 |
|------|-----|
| 이미지 | `registry.example.com/itop/itop` |
| 기본 태그 | `3.2.0` |
| 실행 사용자 | `www-data` (UID 33) |
| 포트 | 80 (HTTP) |

## 비밀값 (ExternalSecret)

`external-secret.yaml`이 Vault에서 DB 자격증명을 자동으로 Kubernetes Secret(`itop-db-secret`)으로 동기화합니다.

| Secret 키 | Vault 경로 | 설명 |
|-----------|-----------|------|
| `username` | `secret/data/dev/db/itop` → `username` | DB 사용자명 |
| `password` | `secret/data/dev/db/itop` → `password` | DB 비밀번호 |

환경을 추가할 때는 overlay 패치로 Vault 경로의 `dev`를 교체합니다.

```yaml
# overlays/prod/patches/external-secret-prod.yaml
- op: replace
  path: /spec/data/0/remoteRef/key
  value: secret/data/prod/db/itop
- op: replace
  path: /spec/data/1/remoteRef/key
  value: secret/data/prod/db/itop
```

## ConfigMap 설정값

`configmap.yaml`에서 관리하는 DB 연결 설정입니다.

| 키 | 기본값 | 설명 |
|----|--------|------|
| `db_host` | (환경별 DB 호스트) | MariaDB/MySQL 호스트명 |
| `db_name` | `itop` | 데이터베이스 이름 |
| `db_port` | `3306` | DB 포트 |
| `db_type` | `mysql` | DB 유형 |

overlay에서 DB 호스트를 환경별로 교체합니다.

```yaml
# overlays/staging/kustomization.yaml
configMapGenerator:
  - name: itop-config
    behavior: merge
    literals:
      - db_host=itop-db.staging.svc.cluster.local
```

## 헬스 체크

iTop은 별도 헬스 엔드포인트가 없으므로 루트 경로(`/`)를 사용합니다.

| 프로브 | 경로 | 초기 대기 | 주기 | 설명 |
|-------|------|---------|------|------|
| liveness | `/` | 60초 | 30초 | PHP 초기화 시간 고려하여 60초 대기 |
| readiness | `/` | 30초 | 10초 | DB 연결 완료 후 트래픽 수신 |

> iTop은 PHP 애플리케이션으로 시작 시간이 길 수 있습니다. `initialDelaySeconds`를 충분히 설정하세요.

## 리소스 사양

| 항목 | 값 |
|------|-----|
| CPU request | 250m |
| CPU limit | 1000m (1 core) |
| Memory request | 512Mi |
| Memory limit | 2Gi |

> iTop은 PHP 애플리케이션으로 메모리 사용량이 높습니다. CMDB 데이터 규모에 따라 조정하세요.

## 볼륨 구성

`readOnlyRootFilesystem: true` 정책으로 인해 PHP가 쓰기를 필요로 하는 경로를 `emptyDir`로 마운트합니다.

| 볼륨 이름 | 마운트 경로 | 용도 |
|----------|-----------|------|
| `tmp` | `/tmp` | PHP 임시 파일 |
| `var-cache` | `/var/cache` | 웹 서버 캐시 |
| `var-run` | `/run` | 프로세스 소켓·PID 파일 |
| `var-log` | `/var/log` | 애플리케이션 로그 |

## 실행 사용자

iTop은 `www-data`(UID 33) 사용자로 실행됩니다. 다른 앱(UID 1000)과 달리 PHP 웹 서버의 관례를 따릅니다.

```yaml
securityContext:
  runAsNonRoot: true
  runAsUser: 33    # www-data
  runAsGroup: 33
  fsGroup: 33
```

## overlay 추가 방법

```bash
mkdir -p app-manifests/itop/overlays/staging
```

```yaml
# overlays/staging/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

resources:
  - ../../base

namespace: itop-staging

commonLabels:
  environment: staging

images:
  - name: registry.example.com/itop/itop
    newTag: "3.2.0"

configMapGenerator:
  - name: itop-config
    behavior: merge
    literals:
      - db_host=itop-db-staging.svc.cluster.local

patches:
  - path: patches/external-secret-staging.yaml
    target:
      kind: ExternalSecret
      name: itop-db-credentials
```

## 보안 설정

- **seccompProfile**: `RuntimeDefault`
- **readOnlyRootFilesystem**: `true` (쓰기 필요 경로는 emptyDir로 처리)
- **runAsUser**: `33` (www-data, 비루트)
- **capabilities**: `drop: [ALL]`
- **allowPrivilegeEscalation**: `false`
- **automountServiceAccountToken**: `false` (API 서버 접근 불필요)
- **Prometheus 스크래핑**: 비활성화 (`prometheus.io/scrape: "false"`)
