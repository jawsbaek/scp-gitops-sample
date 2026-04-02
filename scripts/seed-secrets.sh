#!/usr/bin/env bash
# dev 환경 OpenBao 초기 시크릿 입력
# 경고: 실제 운영에서는 이 스크립트를 사용하지 마세요.
# 자격증명은 반드시 환경변수로 전달받아야 합니다.
set -euo pipefail
set +x  # 디버그 모드 명시적 비활성화 — bao 명령에 시크릿 값이 노출되지 않도록

BAO_ADDR="${BAO_ADDR:-https://vault.example.com}"
export BAO_ADDR
ENV="dev"

echo "=== dev 환경 시크릿 초기 입력 ==="
echo "경고: 플레이스홀더 값을 실제 값으로 교체하세요."

# iTop DB 자격증명
bao kv put "secret/${ENV}/db/itop" \
  username="${ITOP_DB_USER:-itop}" \
  password="${ITOP_DB_PASSWORD:?ITOP_DB_PASSWORD 환경변수 필요}" \
  host="itop-db.itop.svc.cluster.local" \
  port="3306" \
  database="itop"

# Umami DB 자격증명
bao kv put "secret/${ENV}/db/umami" \
  username="${UMAMI_DB_USER:-umami}" \
  password="${UMAMI_DB_PASSWORD:?UMAMI_DB_PASSWORD 환경변수 필요}" \
  host="umami-db-rw.umami.svc.cluster.local" \
  port="5432" \
  database="umami"

# LangGraph Agent DB 자격증명
bao kv put "secret/${ENV}/db/langraph" \
  username="${LANGRAPH_DB_USER:-langraph}" \
  password="${LANGRAPH_DB_PASSWORD:?LANGRAPH_DB_PASSWORD 환경변수 필요}" \
  host="langraph-agent-db-rw.langraph-agent.svc.cluster.local" \
  port="5432" \
  database="langraph_agent"

# LangGraph Agent 앱 시크릿
bao kv put "secret/${ENV}/app/langraph" \
  openai_api_key="${OPENAI_API_KEY:?OPENAI_API_KEY 환경변수 필요}" \
  anthropic_api_key="${ANTHROPIC_API_KEY:-}" \
  agent_secret="${LANGRAPH_AGENT_SECRET:-$(openssl rand -hex 32)}"

# Umami 앱 시크릿
bao kv put "secret/${ENV}/app/umami" \
  app_secret="${UMAMI_APP_SECRET:-$(openssl rand -hex 32)}"

# iTop 앱 시크릿
bao kv put "secret/${ENV}/app/itop" \
  admin_password="${ITOP_ADMIN_PASSWORD:?ITOP_ADMIN_PASSWORD 환경변수 필요}"

echo "=== 시크릿 입력 완료 ==="
