# SCP GitOps 가이드 디렉토리

> `docs/guides/`에는 특정 주제에 집중한 실무 가이드가 모여 있습니다.
> 전체 운영 절차가 필요하면 [operator-guide.md](../operator-guide.md)를 먼저 읽으세요.

---

## 가이드 목록

| 가이드 | 설명 | 대상 독자 | 언제 참조하나 |
|--------|------|-----------|--------------|
| [troubleshooting-guide.md](troubleshooting-guide.md) | 오류 카테고리별 진단·해결 절차 | 운영자, 개발자 | 장애·오류 발생 즉시 |
| [disaster-recovery-checklist.md](disaster-recovery-checklist.md) | 시나리오별 복구 체크리스트 + RTO/RPO | 운영자, 인시던트 대응팀 | 대형 장애 또는 DR 전환 시 |
| [image-id-guide.md](image-id-guide.md) | SCP VM/SKE 이미지 ID 조회·관리 방법 | 인프라 엔지니어 | VM·클러스터 프로비저닝 전 |
| [scp-provider-guide.md](scp-provider-guide.md) | SCP Provider v2 올바른 패턴·제약사항 | 인프라 엔지니어 | IaC 코드 작성·디버깅 시 |
| [policy-development-guide.md](policy-development-guide.md) | OPA/Kyverno/Conftest 정책 작성·테스트 | 플랫폼 엔지니어 | 정책 신규 개발 또는 수정 시 |
| [monitoring-guide.md](monitoring-guide.md) | Prometheus/Grafana/SignOZ 모니터링 설정 | SRE, 운영자 | 모니터링 구성·알림 규칙 설정 시 |

---

## 빠른 선택 도우미

현재 상황에 맞는 가이드를 찾으려면 아래 표를 참조하세요.

| 상황 | 참조 가이드 |
|------|-------------|
| `401 Unauthorized`, `403 Forbidden`, `429 Too Many Requests` 오류 | [troubleshooting-guide.md](troubleshooting-guide.md) |
| ArgoCD `OutOfSync`, `CrashLoopBackOff`, `ImagePullBackOff` | [troubleshooting-guide.md](troubleshooting-guide.md) |
| tofu apply 시 `400 Bad Request`, `DEPLOYING` 충돌 | [scp-provider-guide.md](scp-provider-guide.md) |
| SCP 서버 타입, 서브넷 type, boot_volume 크기 오류 | [scp-provider-guide.md](scp-provider-guide.md) |
| 클러스터 다운, DB 손실, 리전 장애, 보안 침해 | [disaster-recovery-checklist.md](disaster-recovery-checklist.md) |
| VM 또는 SKE 클러스터 프로비저닝 시 이미지 ID 모름 | [image-id-guide.md](image-id-guide.md) |
| 이미지 ID를 tfvars 없이 data source로 동적 조회하고 싶다 | [image-id-guide.md](image-id-guide.md) |
| OPA/Kyverno/Conftest 정책 신규 작성 | [policy-development-guide.md](policy-development-guide.md) |
| CI 정책 검증 실패 원인 파악 | [policy-development-guide.md](policy-development-guide.md) |
| Prometheus/Grafana 알림 설정 | [monitoring-guide.md](monitoring-guide.md) |
| SignOZ 대시보드 구성, SLA 추적 | [monitoring-guide.md](monitoring-guide.md) |
| 처음 이 프로젝트를 운영한다 / 전체 흐름을 이해하고 싶다 | [../operator-guide.md](../operator-guide.md) |

---

## 가이드 선택 흐름

```
어떤 상황인가?
│
├─ 오류 메시지가 있다 (401, 403, 429, CrashLoop, OutOfSync 등)
│   └─ → troubleshooting-guide.md
│
├─ tofu apply / plan 에서 400 오류, 리소스 타입·형식 문제
│   └─ → scp-provider-guide.md
│
├─ 대형 장애 (클러스터 다운, DB 손실, 리전 장애, 보안 침해)
│   └─ → disaster-recovery-checklist.md
│
├─ SCP VM 또는 SKE 클러스터 프로비저닝 중 이미지 ID를 모른다
│   └─ → image-id-guide.md
│
├─ 정책(OPA/Kyverno/Conftest) 신규 작성 또는 CI 정책 실패
│   └─ → policy-development-guide.md
│
├─ 모니터링 대시보드·알림 설정, SLA 추적
│   └─ → monitoring-guide.md
│
└─ 처음 이 프로젝트를 운영한다 / 전체 흐름을 이해하고 싶다
    └─ → ../operator-guide.md (Day-0 ~ Day-2 전체 절차)
```

---

## 관련 문서 맵

```
docs/
├── operator-guide.md          ← 운영 전반 (Day-0~2), 필수 선독
├── provisioning-issues.md     ← SCP API 오류 48건 상세 기록
├── ARCHITECTURE.md            ← 전체 아키텍처 설명
├── NETWORK.md                 ← 네트워크 구성 상세
├── SECURITY.md                ← 보안 정책 및 요구사항
│
├── guides/                    ← 주제별 실무 가이드 (현재 위치)
│   ├── README.md              ← 이 파일
│   ├── troubleshooting-guide.md
│   ├── disaster-recovery-checklist.md
│   ├── image-id-guide.md
│   ├── scp-provider-guide.md
│   ├── policy-development-guide.md
│   └── monitoring-guide.md
│
└── runbooks/                  ← 특정 컴포넌트 장애 대응 런북
    ├── vault-unseal.md
    ├── argocd-disaster-recovery.md
    ├── cluster-recovery.md
    ├── database-failover.md
    └── certificate-rotation.md
```

> **guides vs runbooks 구분**
> - `guides/`: 주제·카테고리 중심 (트러블슈팅, DR, 이미지 조회, 정책 개발, 모니터링 등)
> - `runbooks/`: 특정 컴포넌트 중심 단계별 절차 (Vault, ArgoCD, DB 등)
