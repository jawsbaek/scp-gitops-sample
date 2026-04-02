# /project:security-check - SCP 보안 가이드라인 준수 검사

SCP 보안 정책 및 가이드라인 준수 여부를 종합적으로 검사합니다.

## 실행 단계

### 1단계: 하드코딩된 자격 증명 검사

아래 패턴을 코드베이스 전체에서 검색하세요:

```bash
# access_key, secret_key 직접 할당 패턴 검색
grep -rn 'access_key\s*=\s*"[A-Za-z0-9]' environments/ modules/
grep -rn 'secret_key\s*=\s*"[A-Za-z0-9]' environments/ modules/

# SCP 자격 증명 패턴
grep -rn 'SCP_ACCESS_KEY\s*=\s*"' .
grep -rn 'password\s*=\s*"' environments/ modules/ --include="*.tf"

# Kubernetes Secret에 base64 인코딩되지 않은 평문 값
grep -rn 'stringData:' app-manifests/ cluster-services/
```

발견 시: 즉시 보고하고 환경변수 또는 SCP Secrets Manager로 대체를 권고하세요.

### 2단계: 승인되지 않은 레지스트리 사용 검사

```bash
# registry.example.com 이외의 이미지 레지스트리 사용 검색
grep -rn 'image:' app-manifests/ cluster-services/ gitops-control-plane/ \
  | grep -v 'registry.example.com' \
  | grep -v '#'

# latest 태그 사용 검색
grep -rn 'image:.*:latest' app-manifests/ cluster-services/
grep -rn ':latest"' environments/ modules/
```

허용 레지스트리: `registry.example.com` 전용
위반 시: 내부 레지스트리로의 이미지 마이그레이션을 권고하세요.

### 3단계: Privileged 컨테이너 검사

```bash
# privileged: true 설정 검색
grep -rn 'privileged:\s*true' app-manifests/ cluster-services/

# allowPrivilegeEscalation: true 검색
grep -rn 'allowPrivilegeEscalation:\s*true' app-manifests/ cluster-services/

# runAsRoot 또는 runAsUser: 0 검색
grep -rn 'runAsUser:\s*0' app-manifests/ cluster-services/
grep -rn 'runAsNonRoot:\s*false' app-manifests/ cluster-services/

# readOnlyRootFilesystem 미설정 파드 확인
grep -rL 'readOnlyRootFilesystem' app-manifests/base/ 2>/dev/null
```

### 4단계: 외부 노출 서비스 검사

```bash
# LoadBalancer 타입 서비스 검색
grep -rn 'type:\s*LoadBalancer' app-manifests/ cluster-services/

# 공개 IP 주소 직접 할당 검색
grep -rn 'loadBalancerIP:' app-manifests/ cluster-services/

# NodePort 사용 검색 (승인 여부 확인 필요)
grep -rn 'type:\s*NodePort' app-manifests/ cluster-services/

# Ingress에 TLS 미설정 검색
grep -rn 'tls:' gitops-control-plane/ app-manifests/ | grep -v '#'
```

외부 노출 서비스 발견 시: 허용된 CIDR 범위(`loadBalancerSourceRanges`) 설정 여부를 확인하세요.

### 5단계: 데이터 주권 정책 위반 검사 (Sovereign Cloud)

```bash
# KR-1, KR-2 이외의 리전 설정 검색
grep -rn 'region\s*=' environments/ modules/ \
  | grep -v 'KR-1\|KR-2\|kr-1\|kr-2\|kr-west\|variable\|#'

# 허용되지 않은 Object Storage 엔드포인트 검색
grep -rn 'endpoint\s*=' environments/ \
  | grep -v 'objectstorage.kr-1\|objectstorage.kr-2\|variable\|#'

# 외부 클라우드 프로바이더 리소스 검색
grep -rn 'provider "aws"\|provider "google"\|provider "azurerm"' \
  environments/ modules/
```

### 6단계: Terraform 상태 파일 보안 검사

```bash
# encrypt = true 설정 확인
grep -rn 'encrypt' environments/*/backend.tf

# sse_algorithm 설정 확인
grep -rn 'sse_algorithm' environments/*/backend.tf

# 상태 파일이 SCP Object Storage를 사용하는지 확인
grep -rn 'endpoint.*objectstorage' environments/*/backend.tf
```

## 결과 보고 형식

각 검사 항목별로 아래 형식으로 보고하세요:

```
[검사항목] 심각도: 위험 / 경고 / 정보
  발견 위치: 파일명:줄번호
  내용: 문제가 되는 코드 또는 설정
  권고 조치: 수정 방법 및 대안
```

## 심각도 기준

- **위험**: 즉시 수정 필요 (자격 증명 노출, privileged 컨테이너, 비인가 리전)
- **경고**: 검토 및 수정 권고 (외부 노출 서비스, latest 태그, 누락된 SecurityContext)
- **정보**: 모범 사례 권고 (태그 누락, 네이밍 컨벤션 위반 등)

## 보안 스캔 도구 연동

```bash
# checkov를 사용한 자동 보안 스캔
make security-scan

# 또는 직접 실행
checkov -d environments/ --framework terraform
checkov -d app-manifests/ --framework kubernetes
```
