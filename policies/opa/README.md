# OPA / Conftest 정책 — 역할 및 범위

## 역할 구분 원칙

| 도구 | 실행 시점 | 대상 | 역할 |
|------|-----------|------|------|
| **OPA / Conftest** | CI 파이프라인 (사전 검증) | Terraform plan, IaC 코드 | 인프라 정책 사전 차단 |
| **Kyverno** | 런타임 Admission (실시간) | Kubernetes 리소스 | K8s 워크로드 정책 적용 |

## OPA / Conftest 담당 정책

- `security.rego` — SCP 인프라 보안 (방화벽, 암호화, 포트)
- `data-sovereignty.rego` — 데이터 주권 (허용 리전: kr-west1, kr-east1)
- `networking.rego` — 네트워크 정책 (VPC, 서브넷, 보안 그룹)
- `cost-control.rego` — 비용 제어 (인스턴스 타입, 리소스 한도)

## Kyverno 담당 정책

- `restrict-registries` — registry.example.com 이미지 전용
- `require-labels` — 필수 레이블 (environment, team, managed-by)
- `resource-limits` — CPU/메모리 제한 필수
- `disallow-default-namespace` — default 네임스페이스 배포 금지
- `require-probes` — readiness/liveness probe 필수 (staging/prod)
- `disallow-latest-tag` — latest 태그 금지
- `require-network-policy` — NetworkPolicy 존재 강제
- `restrict-host-ports` — hostPort 사용 금지
- `restrict-volume-types` — hostPath 볼륨 금지
- `require-run-as-nonroot` — non-root 실행 강제 (staging/prod)

## 중복 방지 원칙

- OPA는 Terraform 리소스(aws_*, samsungcloudplatformv2_*)에만 적용
- Kyverno는 K8s 리소스(Pod, Deployment, Namespace 등)에만 적용
- 동일 보안 요건은 한 도구에서만 검증 (중복 없음)
