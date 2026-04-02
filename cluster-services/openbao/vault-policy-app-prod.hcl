# prod 앱 읽기 전용 정책
path "scp/data/apps/prod/*" {
  capabilities = ["read", "list"]
}

path "scp/metadata/apps/prod/*" {
  capabilities = ["list"]
}
