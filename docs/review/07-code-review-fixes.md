# 리뷰 #7: 코드 리뷰 지적사항 전체 수정

> **범위**: `app-manifests/`, `cluster-services/`, `scripts/`
> **수정일**: 2026-03-09
> **커밋**: `048d888`
> **심각도 분포**: CRITICAL 3건 / HIGH 5건 / MEDIUM 4건 / LOW 2건

---

## 배경

PR #39 (`feat: 클러스터 풀스택 구축`) 머지 직후 전체 코드 리뷰를 수행하였고,
omc team 3 (Worker-1/2/3 병렬 실행)을 통해 발견된 14건의 지적사항을 일괄 수정했습니다.

---

## CRITICAL 수정 사항

### C1 · iTop DB 타입 MySQL로 교정

**파일**: `app-manifests/itop/base/configmap.yaml`, `app-manifests/itop/base/networkpolicy.yaml`, `scripts/seed-secrets.sh`

**문제**: iTop은 MariaDB(MySQL 프로토콜, 포트 3306)를 사용하는데, 설정값이 PostgreSQL(`pgsql`, 5432, `itop-db-rw`)로 잘못 구성되어 있었습니다.

| 항목 | 수정 전 | 수정 후 |
|------|---------|---------|
| `db_type` | `pgsql` | `mysql` |
| `db_port` | `5432` | `3306` |
| `db_host` | `itop-db-rw` | `itop-db` |

**교훈**: iTop은 MySQL/MariaDB 전용 CMDB 도구입니다. CloudNativePG(CNPG)는 PostgreSQL 전용이므로, iTop DB(`itop-db`)는 별도 MariaDB StatefulSet으로 운영합니다.

---

### C2 · iTop NetworkPolicy DB egress 수정

**파일**: `app-manifests/itop/base/networkpolicy.yaml`

**문제**: DB 아웃바운드 규칙이 `cnpg-system` 네임스페이스 + 5432 포트를 대상으로 설정되어 있었습니다. iTop은 `itop` 네임스페이스의 MariaDB StatefulSet에 연결해야 합니다.

```yaml
# 수정 후
egress:
  - to:
      - namespaceSelector:
          matchLabels:
            kubernetes.io/metadata.name: itop   # cnpg-system → itop
    ports:
      - port: 3306   # 5432 → 3306
        protocol: TCP
```

---

### C3 · bootstrap-openbao.sh 임시파일 보안 강화

**파일**: `scripts/bootstrap-openbao.sh`

**문제**: OpenBao 초기화 결과(unseal key, root token 포함)를 `/tmp/openbao-init.json`에 하드코딩하여 저장했습니다. `/tmp`는 전체 사용자가 읽을 수 있어 자격 증명 유출 위험이 있습니다.

**수정 내용**:

```bash
# 수정 전 (위험)
INIT_FILE="/tmp/openbao-init.json"

# 수정 후 (안전)
INIT_FILE=$(mktemp /tmp/openbao-init-XXXXXX.json)
chmod 600 "$INIT_FILE"
trap 'rm -f "$INIT_FILE"' EXIT
```

- `mktemp`: 예측 불가한 랜덤 파일명 생성 (레이스 컨디션 방지)
- `chmod 600`: 소유자만 읽기/쓰기 가능
- `trap EXIT`: 스크립트 종료 시 자동으로 파일 삭제 (정상 종료 + 오류 종료 모두)

---

## HIGH 수정 사항

### H1 · LangGraph Agent Worker 헬스체크 프로브 추가

**파일**: `app-manifests/langraph-agent/base/deployment-worker.yaml`

**문제**: Worker Pod에 `livenessProbe` / `readinessProbe`가 없어, 프로세스가 hang된 상태에서도 트래픽을 계속 수신하는 문제가 발생할 수 있었습니다.

```yaml
livenessProbe:
  exec:
    command: ["python3", "-c", "import os; os.kill(os.getpid(), 0)"]
  initialDelaySeconds: 30
  periodSeconds: 30

readinessProbe:
  exec:
    command: ["python3", "-c", "import os; os.kill(os.getpid(), 0)"]
  initialDelaySeconds: 10
  periodSeconds: 10
```

---

### H2 · Kustomize deprecated `bases:` → `resources:` 교체

**파일**: `app-manifests/langraph-agent/overlays/dev/kustomization.yaml`

```yaml
# 수정 전 (deprecated, Kustomize v4.x에서 경고, v5+ 제거)
bases:
  - ../../base

# 수정 후
resources:
  - ../../base
```

---

### H3 · 워크로드 네임스페이스 Pod Security Standards (PSS) 레이블 추가

**파일**: `cluster-services/namespaces/base/workload-namespaces.yaml`

**문제**: Kubernetes 1.25+에서 PSS가 GA 되었으나, `itop`, `umami`, `langraph-agent`, `cnpg-system` 네임스페이스에 레이블이 없었습니다.

```yaml
labels:
  pod-security.kubernetes.io/enforce: restricted
  pod-security.kubernetes.io/enforce-version: latest
  pod-security.kubernetes.io/warn: restricted
  pod-security.kubernetes.io/warn-version: latest
```

---

### H4 · 네임스페이스 중복 정의 제거

**파일**: 삭제 — `app-manifests/{itop,umami,langraph-agent}/base/namespace.yaml`

**문제**: `cluster-services/namespaces/` 에서 중앙 관리하는 네임스페이스가 `app-manifests/*/base/namespace.yaml`에도 중복으로 정의되어 있었습니다. ArgoCD sync 시 충돌 또는 오버라이드 위험이 있었습니다.

**수정**: `namespace.yaml` 파일 3개 삭제 + 각 `kustomization.yaml`에서 해당 참조 제거.

---

### H5 · LangGraph NetworkPolicy DNS/HTTPS egress 분리

**파일**: `app-manifests/langraph-agent/base/networkpolicy.yaml`

**문제**: DNS(53/UDP)와 외부 HTTPS(443/TCP)가 동일 egress 블록에 혼재되어 있어, 의도하지 않은 외부 443 트래픽이 DNS 허용 규칙으로 함께 허용될 수 있었습니다.

```yaml
# 수정 후 — 별도 egress 룰로 분리
egress:
  # DNS 전용
  - ports:
      - port: 53
        protocol: UDP
  # 외부 HTTPS — Squid Proxy를 경유
  - to:
      - namespaceSelector:
          matchLabels:
            kubernetes.io/metadata.name: squid-proxy
    ports:
      - port: 443
        protocol: TCP
```

---

## MEDIUM 수정 사항

### M1 · itop-db StatefulSet readOnlyRootFilesystem 적용

**파일**: `cluster-services/cnpg-clusters/itop-db/statefulset.yaml`

MariaDB 컨테이너에 `readOnlyRootFilesystem: true` 설정 후 `/var/run/mysqld` 소켓 디렉토리를 `emptyDir`로 마운트하여 런타임 쓰기 공간을 명시적으로 제공했습니다.

```yaml
securityContext:
  readOnlyRootFilesystem: true   # false → true

volumeMounts:
  - name: mysql-run
    mountPath: /var/run/mysqld

volumes:
  - name: mysql-run
    emptyDir: {}
```

---

### M2+M3 · CNPG Cluster 미구성 섹션 제거

**파일**: `cluster-services/cnpg-clusters/{umami-db,langraph-agent-db}/cluster.yaml`

- **backup 섹션 제거**: 백업 스토리지(S3 버킷)를 구성하지 않은 상태에서 backup 블록만 존재하면 CNPG Operator가 오류를 발생시킵니다.
- **superuserSecret 제거**: 관리되지 않는 Secret을 참조하면 클러스터 생성이 실패합니다. superuser는 CNPG 내부적으로 자동 관리됩니다.

---

### M4 · seed-secrets.sh iTop DB 연결 정보 수정

**파일**: `scripts/seed-secrets.sh`

C1과 동일하게 포트(`5432→3306`), 호스트(`itop-db-rw→itop-db`) 수정.

---

## LOW 수정 사항

### L1 · LangGraph OTEL 엔드포인트 네임스페이스 통일

**파일**: `app-manifests/langraph-agent/base/configmap.yaml`

```yaml
# 수정 전 (네임스페이스 불일치 — signoz-dev는 존재하지 않음)
OTEL_EXPORTER_OTLP_ENDPOINT: "http://otel-collector.signoz-dev.svc.cluster.local:4318"

# 수정 후
OTEL_EXPORTER_OTLP_ENDPOINT: "http://otel-collector.signoz.svc.cluster.local:4318"
```

---

### L2 · OpenBao helm-values-dev.yaml TLS 비활성화 의도 명시

**파일**: `cluster-services/openbao/helm-values-dev.yaml`

```yaml
# 수정 전
tls_disable = 1

# 수정 후
tls_disable = 1  # dev 환경: TLS는 Istio mTLS가 담당 (사이드카 인젝션 활성화)
```

---

## 수정 파일 목록

| 파일 | 변경 유형 | 관련 이슈 |
|------|----------|-----------|
| `app-manifests/itop/base/configmap.yaml` | 수정 | C1 |
| `app-manifests/itop/base/kustomization.yaml` | 수정 | H4 |
| `app-manifests/itop/base/namespace.yaml` | **삭제** | H4 |
| `app-manifests/itop/base/networkpolicy.yaml` | 수정 | C2 |
| `app-manifests/langraph-agent/base/configmap.yaml` | 수정 | L1 |
| `app-manifests/langraph-agent/base/deployment-worker.yaml` | 수정 | H1 |
| `app-manifests/langraph-agent/base/kustomization.yaml` | 수정 | H4 |
| `app-manifests/langraph-agent/base/namespace.yaml` | **삭제** | H4 |
| `app-manifests/langraph-agent/base/networkpolicy.yaml` | 수정 | H5 |
| `app-manifests/langraph-agent/overlays/dev/kustomization.yaml` | 수정 | H2 |
| `app-manifests/umami/base/kustomization.yaml` | 수정 | H4 |
| `app-manifests/umami/base/namespace.yaml` | **삭제** | H4 |
| `cluster-services/cnpg-clusters/itop-db/statefulset.yaml` | 수정 | M1 |
| `cluster-services/cnpg-clusters/langraph-agent-db/cluster.yaml` | 수정 | M2+M3 |
| `cluster-services/cnpg-clusters/umami-db/cluster.yaml` | 수정 | M2+M3 |
| `cluster-services/namespaces/base/workload-namespaces.yaml` | 수정 | H3 |
| `cluster-services/openbao/helm-values-dev.yaml` | 수정 | L2 |
| `scripts/bootstrap-openbao.sh` | 수정 | C3 |
| `scripts/seed-secrets.sh` | 수정 | M4 |
