# Umami

프라이버시 중심 웹 분석 플랫폼입니다.
Google Analytics 대체제로, 쿠키를 사용하지 않고 사용자 개인정보를 수집하지 않습니다.

## 역할

- **웹 트래픽 분석**: 페이지뷰·방문자·이탈률·세션 시간 추적
- **이벤트 추적**: 클릭·폼 제출 등 사용자 인터랙션 측정
- **대시보드**: 실시간 트래픽 현황 시각화
- **멀티사이트**: 여러 웹사이트를 단일 인스턴스로 관리

## 디렉토리 구조

```
umami/
├── base/
│   ├── kustomization.yaml     # 리소스 목록·공통 레이블
│   ├── deployment.yaml        # Umami Next.js 서버 (포트 3000)
│   ├── service.yaml           # ClusterIP 서비스
│   ├── external-secret.yaml   # DB URL·앱 시크릿 (Vault 연동)
│   └── networkpolicy.yaml     # 네트워크 격리 정책
└── overlays/
    └── dev/
        └── kustomization.yaml
```

## 의존 서비스

| 서비스 | 목적 | 연결 방식 |
|--------|------|----------|
| PostgreSQL | 분석 데이터 저장소 | `DATABASE_URL` Secret (연결 문자열 전체) |
| Vault (via ESO) | DB URL·앱 시크릿 주입 | `cluster-secret-store` (ClusterSecretStore) |

> Umami는 PostgreSQL과 MySQL 모두 지원하지만, 본 프로젝트에서는 PostgreSQL을 사용합니다.

## 이미지

| 항목 | 값 |
|------|-----|
| 이미지 | `registry.example.com/umami/umami` |
| 기본 태그 | `2.13.2` |
| 실행 사용자 | UID 1000 (비루트) |
| 포트 | 3000 (HTTP) |

## 비밀값 (ExternalSecret)

`external-secret.yaml`이 Vault에서 아래 값을 자동으로 Kubernetes Secret으로 동기화합니다.

| Secret 이름 | Secret 키 | Vault 경로 | 설명 |
|-----------|-----------|-----------|------|
| `umami-db-secret` | `database-url` | `secret/data/dev/db/umami` → `database-url` | PostgreSQL 연결 문자열 |
| `umami-app-secret` | `app-secret` | `secret/data/dev/app/umami` → `app-secret` | 세션 서명용 랜덤 문자열 |

### DATABASE_URL 형식

```
postgresql://USERNAME:PASSWORD@HOST:5432/umami
```

Vault에 연결 문자열 전체를 저장합니다. 환경별로 아래와 같이 분리합니다.

```
secret/data/dev/db/umami     → database-url: postgresql://umami:pw@dev-db:5432/umami
secret/data/staging/db/umami → database-url: postgresql://umami:pw@staging-db:5432/umami
secret/data/prod/db/umami    → database-url: postgresql://umami:pw@prod-db:5432/umami
```

### APP_SECRET 생성

```bash
# 랜덤 시크릿 생성 (32바이트 hex)
openssl rand -hex 32
```

생성한 값을 Vault에 저장합니다.

```bash
vault kv put secret/dev/app/umami app-secret="<생성된_값>"
```

## 헬스 체크

Umami는 `/api/health` 엔드포인트를 제공합니다.

```
GET http://umami.umami.svc.cluster.local:3000/api/health
응답: 200 OK {"ok": true}
```

| 프로브 | 경로 | 초기 대기 | 주기 |
|-------|------|---------|------|
| liveness | `/api/health` | 30초 | 30초 |
| readiness | `/api/health` | 15초 | 10초 |

## 리소스 사양

| 항목 | 값 |
|------|-----|
| CPU request | 100m |
| CPU limit | 500m |
| Memory request | 256Mi |
| Memory limit | 512Mi |

> Umami는 Next.js 서버로 상대적으로 경량입니다. 트래픽이 많을 경우 HPA 추가를 권장합니다.

## 볼륨 구성

`readOnlyRootFilesystem: true` 정책에 따라 Next.js가 쓰기를 필요로 하는 경로를 `emptyDir`로 마운트합니다.

| 볼륨 이름 | 마운트 경로 | 용도 |
|----------|-----------|------|
| `tmp` | `/tmp` | 임시 파일 |
| `next-cache` | `/app/.next/cache` | Next.js 빌드 캐시 |

## overlay 추가 방법

```bash
mkdir -p app-manifests/umami/overlays/staging/patches
```

```yaml
# overlays/staging/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

resources:
  - ../../base

namespace: umami-staging

commonLabels:
  environment: staging

images:
  - name: registry.example.com/umami/umami
    newTag: "2.13.2"

patches:
  - path: patches/external-secret-staging.yaml
    target:
      kind: ExternalSecret
      name: umami-db-credentials
  - target:
      kind: Deployment
      name: umami
    patch: |-
      - op: replace
        path: /spec/replicas
        value: 2
```

```yaml
# overlays/staging/patches/external-secret-staging.yaml
- op: replace
  path: /spec/data/0/remoteRef/key
  value: secret/data/staging/db/umami
- op: replace
  path: /spec/data/1/remoteRef/key
  value: secret/data/staging/app/umami
```

## 웹사이트 트래킹 스크립트 추가

Umami 인스턴스가 배포된 후, 분석할 웹사이트에 아래 스크립트를 추가합니다.

```html
<script
  async
  defer
  data-website-id="YOUR_WEBSITE_ID"
  src="https://umami.your-domain.internal/script.js"
></script>
```

Website ID는 Umami 대시보드 → Settings → Websites에서 확인합니다.

## 보안 설정

- **seccompProfile**: `RuntimeDefault`
- **readOnlyRootFilesystem**: `true` (쓰기 필요 경로는 emptyDir로 처리)
- **runAsUser**: `1000` (비루트)
- **capabilities**: `drop: [ALL]`
- **allowPrivilegeEscalation**: `false`
- **automountServiceAccountToken**: `false`
- **Prometheus 스크래핑**: 비활성화 (`prometheus.io/scrape: "false"`)
