# 컨테이너 이미지 서명 및 검증 정책

> Harbor 내부 레지스트리(`registry.example.com`)의 이미지 서명 및 공급망 보안 정책입니다.
> 최종 수정: 2026-03-09 | 적용 범위: 전 환경 (dev/staging/prod)

---

## 정책 요약

| 항목 | dev | staging | prod |
|------|:---:|:-------:|:----:|
| 모든 이미지 registry.example.com 출처 | 필수 | 필수 | 필수 |
| Cosign 이미지 서명 | 권장 | 필수 | 필수 |
| SHA256 다이제스트 고정 | 권장 | 필수 | 필수 |
| SLSA Provenance Attestation | 선택 | 권장 | 필수 |
| SBOM 생성 | 선택 | 필수 | 필수 |
| 취약점 스캔 (Trivy) | 필수 | 필수 | 필수 (차단) |
| `latest` 태그 금지 | X | 필수 | 필수 |

---

## 승인된 이미지 레지스트리

```
registry.example.com/         ← 유일하게 허용된 레지스트리 (메인 Harbor)
service.example.internal/       ← SCP 관리형 레지스트리 (시스템 컴포넌트용)
```

**금지 레지스트리**: `docker.io`, `gcr.io`, `ghcr.io`, `quay.io`, `registry.k8s.io` 등 모든 외부 레지스트리

> 외부 이미지가 필요한 경우: Harbor 프록시 캐시 또는 수동 미러링 후 `registry.example.com`에서 사용

---

## Harbor 프로젝트 구조

```
registry.example.com/
  scp-platform/          # 플랫폼 컴포넌트 (Argo CD, cert-manager 등)
  scp-apps-dev/          # dev 환경 앱 이미지
  scp-apps-staging/      # staging 환경 앱 이미지
  scp-apps-prod/         # prod 환경 앱 이미지 (서명 필수)
  scp-base-images/       # 승인된 베이스 이미지 (Ubuntu, Alpine 등)
  scp-mirror/            # 외부 이미지 미러 (읽기 전용)
```

---

## 이미지 서명 절차 (Cosign + Sigstore)

### 사전 요구사항

```bash
# Cosign 설치 (CI 환경)
curl -sSfL https://github.com/sigstore/cosign/releases/download/v2.2.4/cosign-linux-amd64 \
  -o /usr/local/bin/cosign && chmod +x /usr/local/bin/cosign

# Harbor 로그인
echo "$HARBOR_PASSWORD" | docker login registry.example.com \
  -u "$HARBOR_USERNAME" --password-stdin
```

### 1단계: 이미지 빌드 및 Harbor 푸시

```bash
# 이미지 태그: 환경-버전-커밋해시 형식
IMAGE_TAG="${APP_VERSION}-${CI_COMMIT_SHORT_SHA}"
IMAGE_REF="registry.example.com/scp-apps-prod/${APP_NAME}:${IMAGE_TAG}"

# 빌드
docker build \
  --label "scp.skcc.com/build-date=$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --label "scp.skcc.com/git-commit=${CI_COMMIT_SHA}" \
  --label "scp.skcc.com/pipeline-url=${CI_PIPELINE_URL}" \
  -t "${IMAGE_REF}" .

# Harbor 푸시
docker push "${IMAGE_REF}"

# 다이제스트 추출 (서명에 사용)
IMAGE_DIGEST=$(docker inspect --format='{{index .RepoDigests 0}}' "${IMAGE_REF}")
# 결과 예: registry.example.com/scp-apps-prod/myapp@sha256:abc123...
```

### 2단계: Cosign 키 기반 서명 (Vault에서 키 발급)

```bash
# Vault에서 Cosign 서명 키 발급 (CI ServiceAccount OIDC 인증)
export VAULT_ADDR="https://service.example.internal"
export VAULT_TOKEN=$(vault write -field=token auth/kubernetes/login \
  role="ci-image-signer" jwt="$(cat /var/run/secrets/kubernetes.io/serviceaccount/token)")

# Vault Transit 엔진에서 서명 (키가 Vault 밖으로 나오지 않음)
cosign sign \
  --key "hashivault://cosign-signing-key" \
  --tlog-upload=true \
  --rekor-url="https://rekor.example.com" \
  "${IMAGE_DIGEST}"
```

### 3단계: SLSA Provenance Attestation 생성

```bash
# SLSA Provenance — 빌드 출처 증명
cosign attest \
  --key "hashivault://cosign-signing-key" \
  --rekor-url="https://rekor.example.com" \
  --predicate <(cat <<EOF
{
  "buildType": "https://git.example.com/pipeline",
  "builder": { "id": "${CI_RUNNER_ID}" },
  "invocation": {
    "configSource": {
      "uri": "git.example.com/${CI_PROJECT_PATH}",
      "digest": { "sha1": "${CI_COMMIT_SHA}" },
      "entryPoint": ".gitlab-ci.yml"
    }
  },
  "buildConfig": {
    "steps": [{ "command": ["docker", "build"] }]
  },
  "metadata": {
    "buildStartedOn": "${BUILD_START_TIME}",
    "completeness": { "parameters": true, "environment": true, "materials": true }
  }
}
EOF
) \
  --type https://slsa.dev/provenance/v0.2 \
  "${IMAGE_DIGEST}"
```

### 4단계: 서명 검증

```bash
# 배포 전 서명 검증 (CI 파이프라인 또는 수동 확인)
cosign verify \
  --key "hashivault://cosign-signing-key" \
  --rekor-url="https://rekor.example.com" \
  "${IMAGE_DIGEST}"

# Attestation 검증
cosign verify-attestation \
  --key "hashivault://cosign-signing-key" \
  --type https://slsa.dev/provenance/v0.2 \
  "${IMAGE_DIGEST}"

# 출력 예시 (검증 성공)
# Verification for registry.example.com/scp-apps-prod/myapp@sha256:abc123 --
# The following checks were performed on each of these signatures:
#   - The cosign claims were validated
#   - Existence of the claims in the transparency log was verified offline
#   - The signatures were verified against the specified public key
```

---

## GitLab CI/CD 파이프라인 통합

```yaml
# .gitlab-ci.yml 이미지 빌드·서명 스테이지 예시
stages:
  - build
  - sign
  - scan
  - deploy

variables:
  HARBOR_REGISTRY: "registry.example.com"
  APP_PROJECT: "scp-apps-prod"

build-image:
  stage: build
  image: registry.example.com/scp-platform/docker:24.0
  script:
    - |
      IMAGE_TAG="${CI_COMMIT_TAG:-${CI_COMMIT_SHORT_SHA}}"
      IMAGE_REF="${HARBOR_REGISTRY}/${APP_PROJECT}/${CI_PROJECT_NAME}:${IMAGE_TAG}"
      docker build -t "${IMAGE_REF}" .
      docker push "${IMAGE_REF}"
      # 다이제스트 저장 (다음 스테이지 전달)
      docker inspect --format='{{index .RepoDigests 0}}' "${IMAGE_REF}" > image-digest.txt
  artifacts:
    paths:
      - image-digest.txt

sign-image:
  stage: sign
  image: registry.example.com/scp-platform/cosign:2.2.4
  needs: [build-image]
  script:
    - IMAGE_DIGEST=$(cat image-digest.txt)
    # Vault OIDC 인증으로 서명 키 접근
    - |
      export VAULT_TOKEN=$(vault write -field=token auth/jwt/login \
        role="ci-image-signer" jwt="${CI_JOB_JWT_V2}")
    - |
      cosign sign \
        --key "hashivault://cosign-signing-key" \
        --rekor-url="https://rekor.example.com" \
        --annotation "scp.skcc.com/pipeline-url=${CI_PIPELINE_URL}" \
        --annotation "scp.skcc.com/git-ref=${CI_COMMIT_REF_NAME}" \
        "${IMAGE_DIGEST}"
  only:
    - tags        # 릴리스 태그에서만 서명
    - main        # main 브랜치 커밋도 서명

scan-image:
  stage: scan
  image: registry.example.com/scp-platform/trivy:0.50.0
  needs: [sign-image]
  script:
    - IMAGE_DIGEST=$(cat image-digest.txt)
    - |
      trivy image \
        --exit-code 1 \
        --severity HIGH,CRITICAL \
        --ignore-unfixed \
        --format sarif \
        --output trivy-results.sarif \
        "${IMAGE_DIGEST}"
  artifacts:
    reports:
      sast: trivy-results.sarif
  allow_failure: false   # CRITICAL 취약점 발견 시 파이프라인 중단
```

---

## Kyverno 정책을 통한 서명 검증

운영 환경(prod)에 배포되는 모든 Pod는 Cosign 서명된 이미지만 허용합니다.

**구현 파일**: `policies/kyverno/restrict-registries.yaml` (verify-image-signatures ClusterPolicy)

```yaml
# 정책 핵심 설정 요약
# (전체 내용: policies/kyverno/restrict-registries.yaml 참조)

# 규칙: prod 네임스페이스 Pod — Cosign 서명 검증
verifyImages:
  - imageReferences:
      - "registry.example.com/*"
    attestors:
      - count: 1
        entries:
          - keys:
              publicKeys: |-
                # SCP CI/CD 파이프라인 Cosign 공개 키
                # 실제 운영 키는 Vault에서 관리: hashivault://cosign-signing-key/public
              rekor:
                url: https://rekor.example.com
    attestations:
      - predicateType: https://slsa.dev/provenance/v0.2
        conditions:
          - all:
              - key: "{{ buildType }}"
                operator: Equals
                value: "https://git.example.com/pipeline"
```

**검증 실패 시 동작**:
- `validationFailureAction: enforce` — 미서명 이미지 배포 즉시 차단
- 오류 메시지 예: `[SCP-REG-003] 운영 환경 이미지 다이제스트 필수. 이미지는 SHA256 다이제스트를 사용해야 합니다.`

---

## Cosign 키 관리

### 키 생성 및 Vault 등록

```bash
# Vault Transit 엔진에서 Cosign 키 생성 (키가 Vault 밖으로 절대 노출되지 않음)
vault write transit/keys/cosign-signing-key type=ecdsa-p256

# 공개 키 추출 (Kyverno 정책에 등록용)
vault read -field=public_key transit/keys/cosign-signing-key > cosign-public-key.pem

# 공개 키를 K8s Secret으로 등록 (Kyverno 참조용)
kubectl create secret generic cosign-public-key \
  --from-file=cosign.pub=cosign-public-key.pem \
  -n kyverno
```

### 키 로테이션 절차

| 단계 | 작업 | 담당자 |
|------|------|-------|
| 1 | Vault에서 새 키 버전 생성 (`vault write transit/keys/cosign-signing-key/rotate`) | platform-admin |
| 2 | Kyverno 정책의 `publicKeys` 업데이트 (이전 키 + 새 키 모두 포함, 이중 수용 기간) | platform-admin |
| 3 | CI 파이프라인에서 새 키 버전으로 신규 이미지 서명 | ci-cd-bot 자동 |
| 4 | 이전 키 서명 이미지 재서명 완료 후 Kyverno에서 이전 키 제거 | platform-admin |
| 5 | Vault에서 이전 키 버전 비활성화 | platform-admin |

**로테이션 주기**: 1년 (보안 사고 발생 시 즉시 로테이션)

---

## SBOM(소프트웨어 구성 목록) 요구사항

### 생성 절차

```bash
# Syft로 CycloneDX 형식 SBOM 생성 (이미지 빌드 직후)
syft "${IMAGE_DIGEST}" \
  --output cyclonedx-json \
  --file sbom.cyclonedx.json

# SBOM을 이미지 Attestation으로 첨부 (Cosign)
cosign attest \
  --key "hashivault://cosign-signing-key" \
  --rekor-url="https://rekor.example.com" \
  --predicate sbom.cyclonedx.json \
  --type cyclonedx \
  "${IMAGE_DIGEST}"
```

| 항목 | 설정 |
|------|------|
| SBOM 형식 | CycloneDX JSON (v1.5) |
| 생성 시점 | CI 파이프라인 이미지 빌드 직후 |
| 첨부 방식 | Cosign Attestation (이미지와 함께 Harbor에 저장) |
| 보관 위치 | Harbor Artifact (이미지와 동일 다이제스트), `security-evidence/compliance-evidence/ss/` |
| 검증 도구 | `cosign verify-attestation --type cyclonedx` |

---

## 이미지 태그 전략

| 환경 | 태그 형식 | 예시 | 비고 |
|------|---------|------|------|
| dev | `{version}-dev.{빌드번호}` | `1.2.0-dev.42` | 최신 커밋 기반 |
| staging | `{version}-rc.{빌드번호}` | `1.2.0-rc.3` | 릴리스 후보 |
| prod | `{버전}@sha256:{다이제스트}` | `v1.2.0@sha256:abc...` | 다이제스트 고정 필수 |

**`latest` 태그**: staging/prod 환경에서 **절대 금지** (Kyverno `[SCP-REG-004]` 강제 차단)

---

## 취약점 스캔 정책

| 심각도 | dev | staging | prod |
|--------|:---:|:-------:|:----:|
| CRITICAL | 경고 | 차단 | 차단 |
| HIGH | 경고 | 경고 | 차단 (수정 가능한 경우) |
| MEDIUM | 정보 | 경고 | 경고 |
| LOW | 정보 | 정보 | 정보 |

**스캔 도구**: Trivy (Harbor 내장) + CI 파이프라인 Trivy 스캔 (이중 검사)

---

## 관련 파일

| 파일 | 설명 |
|------|------|
| `policies/kyverno/restrict-registries.yaml` | Kyverno 레지스트리 통제 + 서명 검증 정책 |
| `policies/kyverno/disallow-latest-tag.yaml` | latest 태그 금지 정책 |
| `policies/opa/security.rego` | OPA 보안 정책 (SCP-SEC-001, 002) |
| `cluster-services/openbao/` | Vault/OpenBao 키 관리 설정 |
| `docs/security-requirements/threat-models/gitops-pipeline-threats.md` | 이미지 관련 위협 모델 (S-03, SC-01~04) |
| `docs/security-requirements/compliance/csap.md` | CSAP 공급망 보안 통제 항목 (SS-01~05) |
