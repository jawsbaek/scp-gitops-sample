# 공급망 보안 (Supply Chain Security)

> 컨테이너 이미지 서명, SBOM, Harbor 레지스트리 승인 목록, 의존성 취약점 관리를 다룹니다.

**사용 시기**: 신규 이미지 도입, 레지스트리 정책 변경, 의존성 업데이트, 공급망 보안 감사 수행 시 참조합니다.

---

## 네비게이션

- 상위: [`docs/security-requirements/`](../README.md)
- 이미지 레지스트리 정책 자동화: [`policies/kyverno/restrict-registries.yaml`](../../../policies/kyverno/restrict-registries.yaml)
- 보안 운영 지침: [`docs/SECURITY.md`](../../SECURITY.md)

---

## 문서 목록

| 문서 | 내용 | 사용 시기 |
|------|------|-----------|
| [`image-signing-policy.md`](./image-signing-policy.md) | Harbor 레지스트리 이미지 서명 및 검증 정책 | 이미지 빌드·배포 파이프라인 설계 시 |

---

## SCP 공급망 보안 핵심 원칙

| 원칙 | 요건 | 자동화 검증 |
|------|------|-------------|
| 승인된 레지스트리만 사용 | `registry.example.com` 전용 | `kyverno/restrict-registries.yaml` |
| `latest` 태그 금지 | 명시적 버전 태그 필수 (예: `1.0.0`) | `kyverno/restrict-registries.yaml` |
| 이미지 서명 검증 | Cosign 서명 필수 | `image-signing-policy.md` |
| SBOM 생성 및 보관 | 빌드 시 SBOM 자동 생성 | CI/CD 파이프라인 |
| 취약점 스캔 | 배포 전 CVE 스캔 통과 필수 | Harbor 내장 Trivy |

---

## 관련 자동화

| 파일 | 역할 |
|------|------|
| [`policies/kyverno/restrict-registries.yaml`](../../../policies/kyverno/restrict-registries.yaml) | 비인가 레지스트리·`latest` 태그 차단 |
| [`policies/conftest/terraform.rego`](../../../policies/conftest/terraform.rego) | Terraform 이미지 참조 및 보안 정책 검증 |
| [`.github/workflows/gitops-sync.yaml`](../../../.github/workflows/gitops-sync.yaml) | 이미지 태그 동기화 파이프라인 |

---

## 관련 문서

- 위협 모델 (공급망 위협 시나리오): [`threat-models/gitops-pipeline-threats.md`](../threat-models/gitops-pipeline-threats.md)
- 규제 요건 (CSAP 공급망): [`compliance/csap.md`](../compliance/csap.md)
- 인시던트 대응 (공급망 침해): [`incident-response/credential-breach-playbook.md`](../incident-response/credential-breach-playbook.md)
