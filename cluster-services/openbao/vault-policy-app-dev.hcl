# dev 앱 읽기 전용 정책
path "scp/data/apps/dev/*" {
  capabilities = ["read", "list"]
}

path "scp/metadata/apps/dev/*" {
  capabilities = ["list"]
}

# iTop DB 자격증명
path "secret/data/dev/db/itop" {
  capabilities = ["read"]
}

# Umami DB 자격증명
path "secret/data/dev/db/umami" {
  capabilities = ["read"]
}

# LangGraph Agent DB 자격증명
path "secret/data/dev/db/langraph" {
  capabilities = ["read"]
}

# 앱별 설정 시크릿
path "secret/data/dev/app/*" {
  capabilities = ["read"]
}
