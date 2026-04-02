# staging 앱 읽기 전용 정책
path "scp/data/apps/staging/*" {
  capabilities = ["read", "list"]
}

path "scp/metadata/apps/staging/*" {
  capabilities = ["list"]
}
