# /project:plan - Terraform Plan 실행

특정 환경에 대한 Terraform plan을 실행하여 변경 사항을 미리 확인합니다.

## 사용법

```
/project:plan ENV=dev
/project:plan ENV=staging
/project:plan ENV=prod
```

환경을 지정하지 않으면 사용자에게 환경 선택을 요청하세요.

## 실행 절차

### 사전 검증 (plan 전 필수)

```bash
# 1. 포맷 검사
terraform fmt -check -recursive

# 2. 환경 초기화 확인
make init ENV=${ENV}
```

### Plan 실행

```bash
make plan ENV=${ENV}
```

또는 직접 실행:

```bash
cd environments/${ENV}
terraform plan -out=tfplan-${ENV}.out
```

### Plan 결과 분석

Plan 결과를 분석하여 아래 항목을 보고하세요:

**변경 요약**
- 생성(+): 새로 생성되는 리소스 수 및 목록
- 수정(~): 변경되는 리소스 수 및 변경 내용 요약
- 삭제(-): 삭제되는 리소스 수 및 목록 (위험도 표시)

**보안 검토**
- 허용되지 않은 리전 리소스 생성 여부
- 외부 네트워크 노출 리소스 (LoadBalancer, 공개 IP 등)
- 보안 그룹/방화벽 규칙 변경 사항

**prod 환경 특별 주의사항**
- `prevent_destroy = true` 리소스 삭제 시도 감지
- 다운타임을 유발할 수 있는 변경 사항 (리소스 재생성 등)
- 승인 필요 리소스 목록

## 주의사항

- `plan` 결과는 현재 상태의 **미리보기**이며 실제 인프라를 변경하지 않습니다.
- `apply`는 이 명령어로 실행하지 않습니다. 별도로 `make apply ENV=${ENV}`를 사용하세요.
- prod 환경 plan은 반드시 팀 리뷰 후 apply하세요.
- plan 결과 파일(`tfplan-*.out`)에는 민감 정보가 포함될 수 있으므로 공유에 주의하세요.
- 자격 증명 관련 변수는 출력에서 마스킹 처리하세요.
