# External Secrets Operator 전용 정책 (전체 읽기)
path "scp/data/*" {
  capabilities = ["read", "list"]
}

path "scp/metadata/*" {
  capabilities = ["list"]
}
