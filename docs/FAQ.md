# 자주 묻는 질문 (FAQ)

> SCP GitOps Infrastructure 관련 자주 묻는 질문과 답변입니다.

---

## 목차

- [아키텍처](#-아키텍처)
- [운영](#️-운영)
- [보안](#-보안)
- [트러블슈팅](#-트러블슈팅)

---

## 🏗 아키텍처

### Q1. 이 프로젝트가 무엇인가요?

Samsung Cloud Platform(SCP) 위에 Kubernetes 인프라를 코드로 자동 관리하는 GitOps 플랫폼입니다.
Git에 변경을 push하면 Argo CD가 자동으로 SCP 인프라와 앱 배포를 동기화합니다.

- **IaC 도구**: OpenTofu (Terraform 호환) — SCP 인프라를 `.tf` 코드로 선언
- **GitOps 도구**: Argo CD — Git 상태를 K8s 클러스터에 자동 반영
- **시크릿 관리**: OpenBao (HashiCorp Vault 오픈소스 후속)
- **정책 관리**: OPA, Kyverno, Conftest

자세한 내용: [docs/ARCHITECTURE.md](ARCHITECTURE.md)

---

### Q2. dev / staging / prod 환경은 어떻게 다른가요?

| 항목 | dev | staging | prod |
|------|-----|---------|------|
| Argo CD 동기화 | 자동 | 자동 | 수동 승인 |
| 이미지 태그 | `1.0.0-dev.1` | `1.0.0-rc.1` | `1.0.0` |
| 멀티 AZ | ❌ 단일 AZ | ✅ 2 AZ | ✅ 2 AZ |
| DB 이중화 | ❌ 단일 노드 | ✅ HA | ✅ HA |
| 변경 배포 | `feature/*` PR | `v*.*.*-rc.*` 태그 | `v*.*.*` 태그 |

자세한 내용: [docs/BRANCHING.md](BRANCHING.md)

---

### Q3. SCP 리전은 어디를 사용하나요?

**허용 리전**: `kr-west1` (기본), `kr-east1` (DR/멀티 AZ)

`kr-west2`, `kr-central`, `us-east1` 등 다른 리전은 SCP v2에서 제공하지 않으므로 사용 금지입니다.

---

### Q4. 왜 OpenTofu를 사용하나요? Terraform과 다른가요?

OpenTofu는 HashiCorp Terraform의 오픈소스 포크로, MPL 2.0 라이선스를 사용합니다.
HashiCorp가 Terraform을 BSL 1.1 상용 라이선스로 변경한 이후 대안으로 채택되었습니다.

- **API 100% 호환**: 기존 `.tf` 파일 그대로 사용 가능
- **명령어**: `tofu` (기존 `terraform` 대신)
- **버전**: 1.8.8 (이 프로젝트 기준)

---

### Q5. OpenBao가 무엇이고 왜 사용하나요?

OpenBao는 HashiCorp Vault의 오픈소스 포크(MPL 2.0)로, 시크릿(비밀번호, API 키, 인증서)을 중앙 관리합니다.

- Kubernetes 앱은 External Secrets Operator를 통해 OpenBao에서 시크릿을 자동으로 가져옵니다.
- SCP KMS를 이용한 Auto-Unseal 기능으로 재시작 시 수동 언실 불필요합니다.

자세한 내용: [cluster-services/openbao/README.md](../cluster-services/openbao/README.md)

---

## ⚙️ 운영

### Q6. 새 기능을 배포하는 절차는 어떻게 되나요?

```
1. feature/my-feature 브랜치 생성
2. 코드 변경 후 PR 생성 → CI 자동 실행 (validate, policy-check, security-scan)
3. 코드 리뷰 후 main 머지 → dev 환경 자동 배포
4. dev 검증 완료 → v1.2.3-rc.1 태그 생성 → staging 자동 배포
5. staging 검증 완료 → v1.2.3 태그 생성 → prod 수동 승인 후 배포
```

자세한 내용: [docs/BRANCHING.md](BRANCHING.md)

---

### Q7. IaC 변경사항을 실제 환경에 적용하려면?

```bash
# 1. 변경사항 검증
cd environments/dev
tofu init
tofu validate

# 2. 플랜 확인
AWS_ACCESS_KEY_ID="$SCP_TF_ACCESS_KEY" \
AWS_SECRET_ACCESS_KEY="$SCP_TF_SECRET_KEY" \
tofu plan -var-file=dev.tfvars

# 3. 적용 (dev 환경)
tofu apply -var-file=dev.tfvars

# 주의: /usr/bin/make 사용 (zsh make 충돌 방지)
/usr/bin/make plan ENV=dev
```

자세한 내용: [docs/PROVISIONING.md](PROVISIONING.md)

---

### Q8. Argo CD에서 동기화가 실패하면 어떻게 하나요?

```bash
# 1. 현재 앱 상태 확인
argocd app list
argocd app get <app-name>

# 2. 동기화 오류 확인
argocd app logs <app-name>

# 3. 강제 동기화 (prune 포함)
argocd app sync <app-name> --prune --force

# 4. 앱 재배포
argocd app delete <app-name> --cascade=false
argocd app create ...
```

자세한 내용: [docs/operator-guide.md](operator-guide.md)

---

### Q9. IaC Drift(설정 불일치)는 어떻게 감지하나요?

매주 평일 오전 9시(KST)에 GitHub Actions `drift-detection.yaml` 워크플로우가 자동 실행됩니다.
Drift 감지 시 Slack `#alerts-infra` 채널로 알림이 발송됩니다.

수동 실행:
```bash
tofu plan -refresh=true -var-file=dev.tfvars -detailed-exitcode
# exitcode 2 = 변경사항 있음 (Drift)
```

---

## 🔒 보안

### Q10. 자격 증명은 어디에 저장하나요?

| 자격 증명 | 저장 위치 | 사용 방법 |
|---------|---------|---------|
| SCP Access Key | `~/.scpconf` 또는 환경변수 | `$SCP_TF_ACCESS_KEY` |
| SCP Secret Key | `~/.scpconf` 또는 환경변수 | `$SCP_TF_SECRET_KEY` |
| DB 비밀번호 | OpenBao | `$TF_VAR_db_admin_password` |
| K8s 시크릿 | OpenBao + External Secrets | K8s Secret 자동 생성 |

**절대 금지**: 코드, 설정 파일, Git 히스토리에 자격 증명 하드코딩

---

### Q11. 컨테이너 이미지는 어디서 가져와야 하나요?

**반드시 `registry.example.com`만 사용**합니다.

```yaml
# ✅ 올바른 예시
image: registry.example.com/myapp/backend:1.2.3

# ❌ 잘못된 예시
image: docker.io/myapp/backend:latest
image: registry.scp.samsung.com/myapp/backend:1.2.3
image: myapp/backend  # latest 태그 암묵적 사용
```

외부 이미지가 필요한 경우, registry.example.com에 미러링 후 사용합니다.

자세한 내용: [docs/SECURITY.md](SECURITY.md)

---

### Q12. Pod에 `privileged: true`가 필요한 경우 어떻게 하나요?

SCP 보안 정책상 `privileged: true`는 **절대 금지**입니다.
Kyverno ClusterPolicy `restrict-privileged-containers`가 enforce 모드로 차단합니다.

대안:
- 필요한 Linux Capability만 명시적으로 추가: `capabilities.add: ["NET_ADMIN"]`
- eBPF 도구의 경우 `BPF`, `PERFMON` capability 사용
- Init Container로 초기화 작업 분리

---

### Q13. 보안 감사를 준비하려면 어떤 문서를 참조하나요?

1. [docs/SECURITY.md](SECURITY.md) — 보안 정책 전체
2. [docs/security-requirements/](security-requirements/) — 상세 보안 요구사항
3. [docs/architecture/security-architecture.md](architecture/security-architecture.md) — 보안 아키텍처
4. [docs/review/QUALITY-CHECKLIST.md](review/QUALITY-CHECKLIST.md) — 품질 검수 체크리스트
5. [policies/opa/](../policies/opa/) — OPA 정책 및 단위 테스트

---

## 🔧 트러블슈팅

### Q14. `tofu apply` 시 HTTP 400 오류가 발생하면?

SCP Provider는 400 오류 메시지가 불친절합니다. 주요 원인:

| 오류 패턴 | 원인 | 해결 |
|---------|------|------|
| 서브넷 400 | 타입이 `PUBLIC`/`PRIVATE` | `type = "GENERAL"` 변경 |
| VM 400 | `state` 필드 누락 | `state = "ACTIVE"` 추가 |
| 방화벽 룰 400 | 0.0.0.0/0 CIDR | 구체적 IP/CIDR로 변경 |
| 방화벽 룰 400 | 5룰 초과 (exsmall) | SCP 콘솔에서 small로 업그레이드 |
| 부트볼륨 400 | 8GB 배수 아님 | `size = 16` (최소) |

자세한 내용: [docs/provisioning-issues.md](provisioning-issues.md)

---

### Q15. `kubectl` 명령이 동작하지 않으면?

```bash
# 1. kubeconfig 확인
kubectl config current-context
kubectl config get-contexts

# 2. SKE 클러스터 연결 (Bastion-WAS 경유 필요)
# Bastion-WAS SSH 터널 설정 후
ssh -L 6443:ske-api-server:6443 user@bastion-was-ip

# 3. 로컬에서 접속
kubectl --server=https://localhost:6443 get nodes
```

자세한 내용: [docs/operator-guide.md](operator-guide.md)

---

### Q16. OpenBao가 Sealed 상태가 되면 어떻게 하나요?

```bash
# 1. 상태 확인
kubectl -n openbao exec -it openbao-0 -- bao status

# 2. SCP KMS Auto-Unseal 재시도 (자동 복구 대기)
# KMS 연결이 복구되면 자동으로 Unseal됩니다.

# 3. 긴급 수동 언실 (KMS 사용 불가 시)
kubectl -n openbao exec -it openbao-0 -- bao operator unseal <unseal-key>

# 4. Raft 클러스터 상태 확인
kubectl -n openbao exec -it openbao-0 -- bao operator raft list-peers
```

자세한 내용: [docs/research/incident-gameday-plan.md](research/incident-gameday-plan.md)

---

### Q17. CI/CD 파이프라인이 실패하면 어떻게 확인하나요?

```bash
# GitHub Actions 로그 확인
gh run list --workflow=terraform-validate.yaml
gh run view <run-id>
gh run view <run-id> --log-failed

# 로컬에서 동일 검증 실행
/usr/bin/make validate ENV=dev
/usr/bin/make security-scan
/usr/bin/make policy-test
```

---

### Q18. 이미지를 registry.example.com에 미러링하는 방법은?

```bash
# 예시: OpenBao 이미지 미러링
SOURCE="openbao/openbao:2.2.0"
TARGET="registry.example.com/openbao/openbao:2.2.0"

# Bastion 서버에서 실행 (인터넷 접근 가능)
docker pull "$SOURCE"
docker tag "$SOURCE" "$TARGET"
docker push "$TARGET"

# crane 사용 (더 빠름)
crane copy "$SOURCE" "$TARGET"
```

자세한 내용: [docs/guides/image-id-guide.md](guides/image-id-guide.md)

---

## 추가 도움이 필요하신가요?

| 상황 | 참고 문서 |
|------|---------|
| 처음 인프라 구축 | [PROVISIONING.md](PROVISIONING.md) |
| 운영 중 장애 발생 | [operator-guide.md](operator-guide.md) → [runbooks/](runbooks/) |
| 보안 이슈 | [SECURITY.md](SECURITY.md) |
| 정책 변경 | [CONTRIBUTING.md](CONTRIBUTING.md) |
| SCP API 오류 | [provisioning-issues.md](provisioning-issues.md) |
| 아키텍처 이해 | [architecture/](architecture/) |
