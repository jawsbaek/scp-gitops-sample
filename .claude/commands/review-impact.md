# /project:review-impact — 변경 영향범위 전체 리뷰

현재 git 변경사항을 분석하여 연결관계에 있는 **모든** 문서·README·코드를 검토하고 필요시 업데이트합니다.

> `dependency-map.json` v3 기준: 문서 영향(`[DOC-IMPACT]`)과 코드 영향(`[CODE-IMPACT]`) 두 채널로 진단합니다.

## 실행 단계

### 1단계: 변경 파일 수집

```bash
# staged + unstaged 합산 (중복 제거)
{ git diff --cached --name-only; git diff --name-only; } | sort -u
```

### 2단계: 영향범위 탐지

```bash
for f in $(git diff --cached --name-only; git diff --name-only | sort -u); do
  scripts/find-impact.sh "$f"
done
```

출력 채널:
- `[DOC-IMPACT]` — README·가이드·아키텍처 문서 최신화 필요
- `[CODE-IMPACT]` — 코드 로직·참조·변수 시그니처 검토 필요

### 3단계-A: 문서 영향 처리 (`[DOC-IMPACT]`)

탐지된 문서 파일 각각에 대해:

1. 파일 읽기 → 현재 내용 파악
2. 변경된 소스와 불일치 여부 확인 (변수표, 예제, 다이어그램 설명)
3. 업데이트 적용 또는 수동 검토 항목에 기록

### 3단계-B: 코드 영향 처리 (`[CODE-IMPACT]`)

탐지된 코드 파일 각각에 대해:

1. 파일 읽기 → 변경 파일과의 연결 지점 확인
2. 파악 항목:
   - **Terraform 모듈**: 변수 시그니처 변경 → 호출부 인자 일치 여부
   - **OPA/Rego**: 헬퍼 라이브러리 변경 → import 파일 재검증
   - **Kustomize**: base 변경 → overlay 호환성
   - **CI 워크플로우**: 타겟/버전 변경 → 연관 워크플로우 동기화
   - **클러스터 서비스**: 오퍼레이터 변경 → CR 인스턴스 스펙 호환성
3. 호환성 깨짐 또는 업데이트 필요 시 직접 수정

### 4단계: 결과 보고

```markdown
## 영향범위 리뷰 결과

**분석 기준 변경 파일**: N개
**문서 영향**: M개 | **코드 영향**: K개

### 문서 처리 결과
| 파일 | 조치 |
|------|------|
| docs/NETWORK.md | ✅ 업데이트 적용 |
| modules/vpc/README.md | ✅ 최신 상태 확인 |

### 코드 처리 결과
| 파일 | 조치 |
|------|------|
| modules/environment/main.tf | ✅ 변수 시그니처 일치 확인 |
| environments/dev/main.tf | ⚠️ 인자 업데이트 적용 |

### 수동 검토 필요
- (항목 없음 또는 목록)
```

## 사용 방법

```
/project:review-impact
```

또는 특정 파일 지정:

```
@impact-reviewer <파일경로> 변경사항의 영향범위를 전체 리뷰해줘
```

## 주의사항

- `terraform.tfvars`, `*.key`, `*.pem` 등 민감 파일은 건드리지 않습니다
- prod 환경 코드·문서 수정 시 변경 내용을 명확히 기술합니다
- 코드 영향 파일에서 breaking change 발견 시 즉시 수정 전 사용자에게 확인합니다
- 자동 업데이트 후 반드시 `git diff`로 검토하세요
