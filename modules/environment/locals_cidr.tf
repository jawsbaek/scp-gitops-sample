# Squid VM 아웃바운드 IP 규칙 중앙 관리
# 외부 서비스 CIDR 변경 시 이 파일만 수정하면 됩니다.
# (삼성 정책: 0.0.0.0/0 금지 — 모든 아웃바운드 목적지를 IP/CIDR로 명시)

locals {
  squid_egress_ip_rules = [
    # ── DNS ──────────────────────────────────────────────────────
    { port_min = 53, port_max = 53, protocol = "UDP", cidr = "169.254.169.253/32", description = "SCP VPC DNS 조회" },
    { port_min = 53, port_max = 53, protocol = "UDP", cidr = "8.8.8.8/32", description = "Google Public DNS (백업)" },

    # ── SCP API (api.example-cloud.com) ────────────────────
    { port_min = 80, port_max = 80, protocol = "TCP", cidr = "198.51.100.2/32", description = "api.example-cloud.com HTTP" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "198.51.100.2/32", description = "api.example-cloud.com HTTPS" },
    { port_min = 80, port_max = 80, protocol = "TCP", cidr = "198.51.100.1/32", description = "api.example-cloud.com HTTP" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "198.51.100.1/32", description = "api.example-cloud.com HTTPS" },

    # ── Infobank (인증·파일업로드·메시지) ─────────────────────────
    { port_min = 80, port_max = 80, protocol = "TCP", cidr = "203.0.113.10/32", description = "Infobank HTTP" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "203.0.113.10/32", description = "Infobank HTTPS" },
    { port_min = 80, port_max = 80, protocol = "TCP", cidr = "203.0.113.11/32", description = "Infobank HTTP" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "203.0.113.11/32", description = "Infobank HTTPS" },
    { port_min = 80, port_max = 80, protocol = "TCP", cidr = "203.0.113.12/32", description = "Infobank HTTP" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "203.0.113.12/32", description = "Infobank HTTPS" },

    # ── CTEM 위협센싱 ─────────────────────────────────────────────
    { port_min = 8834, port_max = 8834, protocol = "TCP", cidr = "203.0.113.20/32", description = "CTEM 위협센싱 서버 (8834)" },

    # ── GitHub (출처: https://api.github.com/meta — 공식 4개 CIDR) ─
    { port_min = 80, port_max = 80, protocol = "TCP", cidr = "192.30.252.0/22", description = "GitHub HTTP (hooks/web/api/git)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "192.30.252.0/22", description = "GitHub HTTPS (hooks/web/api/git)" },
    { port_min = 80, port_max = 80, protocol = "TCP", cidr = "185.199.108.0/22", description = "GitHub Static Assets HTTP" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "185.199.108.0/22", description = "GitHub Static Assets HTTPS" },
    { port_min = 80, port_max = 80, protocol = "TCP", cidr = "140.82.112.0/20", description = "GitHub Main HTTP" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "140.82.112.0/20", description = "GitHub Main HTTPS" },
    { port_min = 80, port_max = 80, protocol = "TCP", cidr = "143.55.64.0/20", description = "GitHub Additional HTTP" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "143.55.64.0/20", description = "GitHub Additional HTTPS" },

    # ── Docker Hub (auth: Cloudflare AS13335 공식 목록) ───────────
    # 출처: https://www.cloudflare.com/ips-v4
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "173.245.48.0/20", description = "Docker Hub (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "103.21.244.0/22", description = "Docker Hub (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "103.22.200.0/22", description = "Docker Hub (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "103.31.4.0/22", description = "Docker Hub (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "141.101.64.0/18", description = "Docker Hub (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "108.162.192.0/18", description = "Docker Hub (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "190.93.240.0/20", description = "Docker Hub (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "188.114.96.0/20", description = "Docker Hub (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "197.234.240.0/22", description = "Docker Hub (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "198.41.128.0/17", description = "Docker Hub (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "162.158.0.0/15", description = "Docker Hub (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "104.16.0.0/13", description = "Docker Hub registry (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "104.24.0.0/14", description = "Docker Hub registry (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "172.64.0.0/13", description = "Docker Hub registry (Cloudflare)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "131.0.72.0/22", description = "Docker Hub registry (Cloudflare)" },

    # ── registry.k8s.io / pkg.dev (Google Cloud 공식 대역) ────────
    # 주의: Kubernetes 프로젝트는 정적 IP 미제공 → 내부 미러 운영 강력 권장
    # 출처: https://www.gstatic.com/ipranges/goog.json (Google 공식 게시)
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "34.0.0.0/15", description = "Google Cloud (registry.k8s.io)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "34.64.0.0/10", description = "Google Cloud (registry.k8s.io)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "35.184.0.0/13", description = "Google Cloud (registry.k8s.io)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "35.192.0.0/14", description = "Google Cloud (pkg.dev)" },
    { port_min = 443, port_max = 443, protocol = "TCP", cidr = "142.250.0.0/15", description = "Google CDN (pkg.dev)" },

    # ── Ubuntu 패키지 저장소 (Canonical AS41231) ──────────────────
    # 출처: RIPE NCC AS41231 — https://stat.ripe.net/AS41231
    { port_min = 80, port_max = 80, protocol = "TCP", cidr = "91.189.91.0/24", description = "Ubuntu archive.ubuntu.com (Canonical)" },
    { port_min = 80, port_max = 80, protocol = "TCP", cidr = "91.189.92.0/24", description = "Ubuntu security.ubuntu.com (Canonical)" },
    { port_min = 80, port_max = 80, protocol = "TCP", cidr = "185.125.190.0/24", description = "Ubuntu archive mirror (Canonical)" },
  ]

  # Squid ACL: TCP CIDR 목록 (squid.conf allowed_ips 주입용)
  squid_allowed_ips = distinct([for r in local.squid_egress_ip_rules : r.cidr if r.protocol == "TCP"])
}
