#!/usr/bin/env bash
# find-impact.sh — 변경 파일 기준 영향받는 파일 목록 출력
# 사용법: scripts/find-impact.sh <파일경로> [파일경로2 ...]
# Claude Code PostToolUse 훅 및 pre-commit 훅에서 자동 호출됨

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
DEP_MAP="$PROJECT_ROOT/.claude/dependency-map.json"

if [[ ! -f "$DEP_MAP" ]]; then
  exit 0
fi

if [[ $# -eq 0 ]]; then
  exit 0
fi

# 파일 경로를 프로젝트 루트 기준 상대경로로 정규화
normalize_path() {
  local path="$1"
  # 절대경로면 프로젝트 루트 기준 상대경로로 변환
  if [[ "$path" == "$PROJECT_ROOT"* ]]; then
    path="${path#$PROJECT_ROOT/}"
  fi
  # 앞쪽 ./  제거
  path="${path#./}"
  echo "$path"
}

# 패턴이 파일 경로와 일치하는지 확인 (디렉토리 prefix 및 정확한 파일명 매칭)
matches_pattern() {
  local file="$1"
  local pattern="$2"
  # 패턴 끝의 / 는 디렉토리 prefix 매칭
  if [[ "$pattern" == */ ]]; then
    [[ "$file" == "$pattern"* ]] && return 0
    [[ "$file" == *"/$pattern"* ]] && return 0
    [[ "$file" == "${pattern%/}"* ]] && return 0
  else
    [[ "$file" == "$pattern" ]] && return 0
    [[ "$file" == *"$pattern"* ]] && return 0
  fi
  return 1
}

# Python3으로 JSON 파싱 (stdlib만 사용)
find_affected() {
  local changed_files=("$@")

  python3 - "$DEP_MAP" "${changed_files[@]}" << 'PYEOF'
import json
import sys
import os

dep_map_path = sys.argv[1]
changed_files = sys.argv[2:]

with open(dep_map_path) as f:
    data = json.load(f)

def matches(file_path, pattern):
    # 디렉토리 패턴 (끝이 /)
    if pattern.endswith('/'):
        dir_prefix = pattern.rstrip('/')
        if file_path.startswith(dir_prefix + '/') or file_path.startswith(pattern):
            return True
        # 파일명에 패턴이 포함된 경우
        if dir_prefix in file_path:
            return True
    else:
        # 정확한 파일명 매칭
        if file_path == pattern or file_path.endswith('/' + pattern):
            return True
        # 파일 경로에 패턴이 포함
        if pattern in file_path:
            return True
    return False

doc_affected = set()   # affects: 문서·README 최신화 대상
code_affected = set()  # code_affects: 코드 로직·참조 검토 대상
triggered_rules = []

for changed in changed_files:
    for rule in data.get('rules', []):
        for pattern in rule.get('patterns', []):
            if matches(changed, pattern):
                for affect in rule.get('affects', []):
                    if affect not in changed_files:
                        doc_affected.add(affect)
                for affect in rule.get('code_affects', []):
                    if affect not in changed_files:
                        code_affected.add(affect)
                triggered_rules.append(rule.get('description', pattern))
                break

if doc_affected or code_affected:
    print(f"[IMPACT-REVIEW] 변경된 파일: {', '.join(changed_files)}")

if doc_affected:
    print(f"[DOC-IMPACT] 영향받는 문서 ({len(doc_affected)}개) — 내용 최신화 필요:")
    for f in sorted(doc_affected):
        print(f"[DOC-IMPACT]   - {f}")

if code_affected:
    print(f"[CODE-IMPACT] 영향받는 코드 ({len(code_affected)}개) — 로직·참조 검토 필요:")
    for f in sorted(code_affected):
        print(f"[CODE-IMPACT]   - {f}")

if triggered_rules and (doc_affected or code_affected):
    unique_rules = list(dict.fromkeys(triggered_rules))
    print(f"[IMPACT-REVIEW] 적용된 규칙: {', '.join(unique_rules)}")
PYEOF
}

# 인자로 받은 모든 파일에 대해 영향범위 탐지
NORMALIZED=()
for arg in "$@"; do
  NORMALIZED+=("$(normalize_path "$arg")")
done

find_affected "${NORMALIZED[@]}"
