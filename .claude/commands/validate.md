# /project:validate - Terraform 전체 검증

SCP GitOps 프로젝트의 Terraform 코드 전체 검증을 수행합니다.

## 실행 단계

아래 순서대로 검증을 수행하고 각 단계의 결과를 보고하세요.

### 1단계: 포맷 검사

```bash
terraform fmt -check -recursive
```

오류 발생 시 어떤 파일이 포맷 규칙을 위반하는지 목록으로 출력하세요.
자동 수정이 필요하면 사용자에게 `terraform fmt -recursive` 실행 여부를 확인 후 진행하세요.

### 2단계: 환경별 Terraform 검증

각 환경(dev, staging, prod)에 대해 순서대로 실행하세요:

```bash
cd environments/dev && terraform validate
cd environments/staging && terraform validate
cd environments/prod && terraform validate
```

초기화가 필요한 경우: `make init ENV={환경명}` 먼저 실행

### 3단계: tflint 정적 분석

```bash
# 모듈 디렉토리 검사
tflint --chdir=modules/

# 환경별 검사
tflint --chdir=environments/dev/
tflint --chdir=environments/staging/
tflint --chdir=environments/prod/
```

### 4단계: OPA 정책 테스트

```bash
make policy-test
```

또는 개별 실행:

```bash
conftest test environments/dev/ --policy policies/opa/
conftest test environments/staging/ --policy policies/opa/
conftest test environments/prod/ --policy policies/opa/
```

### 5단계: Kyverno 정책 검증

```bash
# Kyverno CLI를 사용한 매니페스트 검증
kyverno apply policies/kyverno/ --resource app-manifests/base/
kyverno apply policies/kyverno/ --resource cluster-services/
```

또는:

```bash
make policy-test
```

## 결과 보고 형식

각 단계별로 아래 형식으로 결과를 출력하세요:

```
[단계명] 상태: 통과 / 실패
  - 오류/경고 내용 (있는 경우)
  - 영향받는 파일 목록
```

최종적으로 전체 검증 결과 요약 및 수정이 필요한 항목 목록을 제공하세요.

## 주의사항

- `terraform.tfvars` 파일에 자격 증명이 포함된 경우 출력에서 마스킹하세요.
- prod 환경 검증 시 실제 apply는 절대 수행하지 마세요.
- 검증 중 발견된 보안 이슈(하드코딩된 자격 증명, 잘못된 리전 등)는 즉시 보고하세요.
