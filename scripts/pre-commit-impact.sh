#!/usr/bin/env bash
# pre-commit-impact.sh — git commit 시 영향범위 경고 출력
# staged 파일 기준으로 함께 업데이트해야 할 문서·README를 경고로 알려줍니다.
# 주의: 이 훅은 커밋을 차단하지 않습니다 (WARNING만 출력).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
FIND_IMPACT="$SCRIPT_DIR/find-impact.sh"

if [[ ! -f "$FIND_IMPACT" ]]; then
  exit 0
fi

# staged 파일 목록
STAGED_FILES=$(git diff --cached --name-only 2>/dev/null || true)

if [[ -z "$STAGED_FILES" ]]; then
  exit 0
fi

# staged 파일을 배열로 변환
mapfile -t STAGED_ARRAY <<< "$STAGED_FILES"

# 영향범위 탐지
IMPACT_OUTPUT=$("$FIND_IMPACT" "${STAGED_ARRAY[@]}" 2>/dev/null || true)

if [[ -z "$IMPACT_OUTPUT" ]]; then
  exit 0
fi

# staged에 이미 포함된 파일은 제외하여 경고 대상만 필터링
WARNED_DOC=false
WARNED_CODE=false
while IFS= read -r line; do
  # 문서 영향 파일
  if [[ "$line" == "[DOC-IMPACT]   - "* ]]; then
    affected_file="${line#[DOC-IMPACT]   - }"
    if ! echo "$STAGED_FILES" | grep -qF "$affected_file"; then
      if [[ "$WARNED_DOC" == false ]]; then
        echo ""
        echo "┌─────────────────────────────────────────────────────────────┐"
        echo "│  📝  DOC-IMPACT: 내용 최신화 권고 문서                     │"
        echo "└─────────────────────────────────────────────────────────────┘"
        WARNED_DOC=true
      fi
      if [[ -f "$PROJECT_ROOT/$affected_file" ]]; then
        echo "  📄 $affected_file"
      else
        echo "  📄 $affected_file  (파일 없음 — 생성 필요할 수 있음)"
      fi
    fi
  fi
  # 코드 영향 파일
  if [[ "$line" == "[CODE-IMPACT]   - "* ]]; then
    affected_file="${line#[CODE-IMPACT]   - }"
    if ! echo "$STAGED_FILES" | grep -qF "$affected_file"; then
      if [[ "$WARNED_CODE" == false ]]; then
        echo ""
        echo "┌─────────────────────────────────────────────────────────────┐"
        echo "│  🔍  CODE-IMPACT: 로직·참조 검토 권고 코드                 │"
        echo "└─────────────────────────────────────────────────────────────┘"
        WARNED_CODE=true
      fi
      if [[ -f "$PROJECT_ROOT/$affected_file" ]] || [[ -d "$PROJECT_ROOT/$affected_file" ]]; then
        echo "  🔧 $affected_file"
      else
        echo "  🔧 $affected_file  (경로 없음 — 확인 필요)"
      fi
    fi
  fi
done <<< "$IMPACT_OUTPUT"

if [[ "$WARNED_DOC" == true ]] || [[ "$WARNED_CODE" == true ]]; then
  echo ""
  echo "  위 파일들이 변경 영향권에 있습니다."
  echo "  업데이트 후 'git add <파일>' 하거나, 지금 커밋하려면 그대로 진행하세요."
  echo "  (이 경고는 커밋을 차단하지 않습니다)"
  echo ""
fi

exit 0
