# SCP GitOps 아키텍처 문서

> Samsung Cloud Platform(SCP) 기반 GitOps 인프라의 상세 아키텍처 문서 모음

---

이 디렉토리는 SCP GitOps 인프라의 아키텍처를 주제별로 분리하여 상세히 기술합니다.
전체 개요는 [상위 ARCHITECTURE.md](../ARCHITECTURE.md)를 참고하세요.

## 문서 목록

| 문서 | 설명 |
|------|------|
| [overview.md](./overview.md) | 전체 시스템 아키텍처 개요 — 4-레이어 구조, 기술 스택, 환경 독립성 |
| [network-topology.md](./network-topology.md) | 네트워크 토폴로지 상세 — VPC, 서브넷, 보안그룹, Squid 프록시 트래픽 흐름 |
| [gitops-flow.md](./gitops-flow.md) | GitOps 워크플로우 — 개발자 → Git → CI/CD → ArgoCD → Kubernetes 전 과정 |
| [security-architecture.md](./security-architecture.md) | 보안 아키텍처 — 정책 계층, 인증/인가, 암호화, 시크릿 관리 |

## 문서 간 관계

```mermaid
graph TD
    OV["overview.md<br/>전체 개요"]
    NET["network-topology.md<br/>네트워크"]
    GIT["gitops-flow.md<br/>GitOps 워크플로우"]
    SEC["security-architecture.md<br/>보안"]

    OV --> NET
    OV --> GIT
    OV --> SEC
    NET --> SEC
    GIT --> SEC
```

## 관련 문서

- [docs/ARCHITECTURE.md](../ARCHITECTURE.md) — Provider 설정, 노드풀, SCP 제약사항
- [docs/NETWORK.md](../NETWORK.md) — 보안 그룹 규칙, 포트 레퍼런스
- [docs/SECURITY.md](../SECURITY.md) — 보안 정책 체크리스트
- [docs/PROVISIONING.md](../PROVISIONING.md) — 환경 구축 단계별 절차
