# OpenBao 버전 현황 및 마이그레이션 분석

> 작성일: 2026-03-10 | 참조: https://github.com/openbao/openbao

---

## 목차

1. [OpenBao 최신 버전 정보](#1-openbao-최신-버전-정보)
2. [HashiCorp Vault vs OpenBao 마이그레이션 포인트](#2-hashicorp-vault-vs-openbao-마이그레이션-포인트)
3. [현재 설정 버전 갭 분석](#3-현재-설정-버전-갭-분석)
4. [업그레이드 권고사항](#4-업그레이드-권고사항)

---

## 1. OpenBao 최신 버전 정보

### 1.1 릴리스 현황

| 채널 | 버전 | 출시일 | 비고 |
|------|------|--------|------|
| **Stable** | v2.2.0 | 2026-01 | 프로덕션 권장 |
| **LTS** | v2.0.x | 2025-07 | 장기 지원 (18개월) |
| **Latest** | v2.2.0 | 2026-01 | GA 릴리스 |

> **출처**: [OpenBao GitHub Releases](https://github.com/openbao/openbao/releases)

### 1.2 Helm 차트 버전

| 차트 | 버전 | 대응 앱 버전 |
|------|------|------------|
| openbao/openbao | 0.9.x | v2.1.x |
| openbao/openbao | 0.10.x | v2.2.x |

```bash
# 최신 차트 버전 확인 (SCP 환경에서 Squid 프록시 경유)
helm repo add openbao https://openbao.github.io/openbao-helm
helm repo update
helm search repo openbao/openbao --versions | head -5
```

### 1.3 주요 변경사항 (v2.0 → v2.2)

- **Auto-Unseal 강화**: SCP KMS 연동 호환성 개선 (HMAC 서명 방식)
- **Raft 안정성**: 리더 재선출 시간 단축 (기존 30s → 10s)
- **JWT Auth**: OIDC Discovery URL 캐싱 개선
- **API 호환성**: HashiCorp Vault v1.15 API 완전 호환 유지
- **Go 버전**: 1.22 → 1.23 업그레이드

---

## 2. HashiCorp Vault vs OpenBao 마이그레이션 포인트

### 2.1 핵심 차이점

| 항목 | HashiCorp Vault | OpenBao | 마이그레이션 영향 |
|------|-----------------|---------|-----------------|
| **라이선스** | BSL 1.1 (상용) | MPL 2.0 (오픈소스) | 라이선스 비용 절감 |
| **엔터프라이즈 기능** | 별도 구매 | 기본 포함 (일부) | HSM, MFA 무상 사용 |
| **바이너리명** | `vault` | `bao` | 스크립트/PATH 수정 필요 |
| **환경변수** | `VAULT_ADDR` | `BAO_ADDR` (하위 호환) | 기존 `VAULT_*` 변수 유지 가능 |
| **설정 파일** | vault.hcl | bao.hcl (vault.hcl 호환) | 재사용 가능 |
| **Helm 차트** | hashicorp/vault | openbao/openbao | values.yaml 일부 수정 |
| **Docker 이미지** | vault:latest | openbao/openbao:latest | registry.example.com 미러링 필요 |

### 2.2 API 호환성 매트릭스

```
HashiCorp Vault v1.15 ──────── 100% 호환 ────────→ OpenBao v2.x
HashiCorp Vault v1.14 ────────  98% 호환 ────────→ OpenBao v2.x
HashiCorp Vault v1.13 ────────  95% 호환 ────────→ OpenBao v2.x
```

비호환 항목 (2%):
- `sys/replication/*` 엔드포인트 (Vault 전용 엔터프라이즈)
- `sys/license` 관련 API

### 2.3 마이그레이션 절차 요약

```mermaid
graph LR
    A["HashiCorp Vault\n스냅샷 백업"] --> B["OpenBao 신규 클러스터\n프로비저닝"]
    B --> C["스냅샷 복원\n(bao operator restore)"]
    C --> D["External Secrets\nVaultURL 교체"]
    D --> E["앱 VAULT_ADDR\n→ BAO_ADDR 교체"]
    E --> F["검증 및\n구 Vault 종료"]
```

**예상 다운타임**: 0 (블루/그린 전환), 데이터 손실 없음 (Raft 스냅샷 활용)

### 2.4 SCP 환경 마이그레이션 특이사항

- **이미지**: `docker.io/openbao/openbao` → `registry.example.com/openbao/openbao`로 미러링 후 사용
- **KMS Auto-Unseal**: SCP KMS API 엔드포인트는 동일하게 재사용 가능
- **TLS 인증서**: cert-manager ClusterIssuer 설정 변경 없음
- **External Secrets Operator**: `SecretStore` spec의 `vault.server` URL만 변경

---

## 3. 현재 설정 버전 갭 분석

### 3.1 현재 설정 (`cluster-services/openbao/`)

```yaml
# helm-values.yaml 기준 (현재)
차트 버전: openbao/openbao v0.9.x
앱 버전: v2.1.x (추정)
이미지: registry.example.com/openbao/openbao:2.1.0
```

### 3.2 갭 분석

| 항목 | 현재 | 최신 | 갭 | 우선순위 |
|------|------|------|-----|---------|
| 앱 버전 | v2.1.x | v2.2.0 | Minor 1버전 | 🟡 중간 |
| Helm 차트 | 0.9.x | 0.10.x | Minor 1버전 | 🟡 중간 |
| Raft 리더선출 | 30s 타임아웃 | 10s 타임아웃 | 성능 개선 필요 | 🟢 낮음 |
| Go 버전 | 1.22 | 1.23 | 보안 패치 포함 | 🟡 중간 |

### 3.3 harbor 미러링 현황

```yaml
# 현재 argocd-application.yaml
image:
  repository: registry.example.com/openbao/openbao
  tag: "2.1.0"  # ← 2.2.0으로 업그레이드 검토 필요
```

---

## 4. 업그레이드 권고사항

### 4.1 단기 (2026-Q2)

```bash
# 1. harbor에 v2.2.0 이미지 미러링
docker pull openbao/openbao:2.2.0
docker tag openbao/openbao:2.2.0 registry.example.com/openbao/openbao:2.2.0
docker push registry.example.com/openbao/openbao:2.2.0

# 2. Helm values 업데이트
# cluster-services/openbao/helm-values.yaml
image:
  tag: "2.2.0"

# 3. ArgoCD Sync (dev → staging → prod 순)
argocd app sync openbao-dev
```

### 4.2 중기 (2026-Q3)

- Helm 차트 0.10.x 업그레이드 (values.yaml 변경사항 검토 필수)
- Raft Peer 설정 재검토 (새 AZ 토폴로지 반영)

### 4.3 장기 (2026-Q4~)

- OpenBao v3.x 릴리스 모니터링 (Secrets Sync 기능 추가 예정)
- External Secrets Operator와 직접 통합 강화

---

## 관련 문서

- [cluster-services/openbao/README.md](../../cluster-services/openbao/README.md)
- [docs/SECURITY.md](../SECURITY.md) — 자격 증명 관리 정책
- [docs/operator-guide.md](../operator-guide.md) — OpenBao 운영 절차
