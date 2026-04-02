# 네트워킹 정책 - 외부 노출 차단
# OPA Gatekeeper 정책: 승인된 CIDR 범위 외 외부 LoadBalancer 서비스 차단
package scp.networking

import future.keywords.in
import future.keywords.if
import future.keywords.contains

# ============================================================
# 정책 메타데이터
# ============================================================
# 정책명: scp-networking-policy
# 버전: v1.0.0
# 적용 범위: 모든 클러스터 네임스페이스
# 목적: SCP Sovereign Cloud 환경에서 무단 외부 노출 방지

# ============================================================
# 허용된 외부 IP CIDR 목록 (SCP 승인 IP 대역)
# ============================================================
allowed_external_cidrs := {
    "10.0.0.0/8",       # SCP 내부 네트워크
    "172.16.0.0/12",    # SCP 관리 네트워크
    "192.168.0.0/16",   # SCP 클러스터 내부
    "100.64.0.0/10",    # SCP VPN 대역
}

# SCP 승인된 외부 서비스 (예외 허용 목록)
approved_external_services := {
    "scp-ingress-lb",           # 공식 인그레스 LoadBalancer
    "istio-ingressgateway",     # Istio 인그레스 게이트웨이
    "nginx-ingress-controller", # Nginx 인그레스 컨트롤러
}

# ============================================================
# 위반 감지 규칙
# ============================================================

# 규칙 1: 승인되지 않은 LoadBalancer 서비스 차단
deny[msg] {
    input.review.object.kind == "Service"
    input.review.object.spec.type == "LoadBalancer"

    # 승인된 서비스 이름이 아닌 경우
    service_name := input.review.object.metadata.name
    not service_name in approved_external_services

    # 승인 어노테이션이 없는 경우
    not approved_annotation_present

    msg := sprintf(
        "[SCP-NET-001] 미승인 LoadBalancer 서비스 차단: '%s' (네임스페이스: '%s'). 외부 노출을 위해서는 플랫폼팀 승인이 필요합니다.",
        [service_name, input.review.object.metadata.namespace]
    )
}

# 규칙 2: 외부 IP 어노테이션 검증
deny[msg] {
    input.review.object.kind == "Service"

    # 외부 IP 설정 확인
    external_ips := input.review.object.spec.externalIPs
    count(external_ips) > 0

    # 허용된 CIDR 범위에 속하는지 확인
    some ip in external_ips
    not ip_in_allowed_cidrs(ip)

    msg := sprintf(
        "[SCP-NET-002] 허용되지 않은 외부 IP 설정: '%s' 서비스에 비승인 IP '%s' 설정 시도.",
        [input.review.object.metadata.name, ip]
    )
}

# 규칙 3: NodePort 사용 제한 (운영 환경)
deny[msg] {
    input.review.object.kind == "Service"
    input.review.object.spec.type == "NodePort"

    # 운영 네임스페이스 확인
    namespace := input.review.object.metadata.namespace
    is_production_namespace(namespace)

    # 승인 어노테이션 없음
    not approved_annotation_present

    msg := sprintf(
        "[SCP-NET-003] 운영 환경 NodePort 서비스 차단: '%s' (네임스페이스: '%s'). NodePort는 보안 위험이 있습니다.",
        [input.review.object.metadata.name, namespace]
    )
}

# 규칙 4: 인그레스 도메인 검증
deny[msg] {
    input.review.object.kind == "Ingress"

    # 호스트 목록 확인
    some rule in input.review.object.spec.rules
    host := rule.host

    # 승인된 도메인이 아닌 경우
    not is_approved_domain(host)

    msg := sprintf(
        "[SCP-NET-004] 미승인 인그레스 도메인 차단: '%s'. 승인된 도메인(service.example.internal, .skcc.com)만 허용됩니다.",
        [host]
    )
}

# 규칙 5: 네트워크 정책 없는 네임스페이스 경고
warn[msg] {
    input.review.object.kind == "Namespace"

    # 네트워크 정책 레이블 확인
    not input.review.object.metadata.labels["network-policy"]

    msg := sprintf(
        "[SCP-NET-005] 경고: 네임스페이스 '%s'에 네트워크 정책 레이블이 없습니다. 'network-policy: enabled' 레이블을 추가하세요.",
        [input.review.object.metadata.name]
    )
}

# ============================================================
# 헬퍼 함수
# ============================================================

# 승인 어노테이션 존재 여부 확인
approved_annotation_present if {
    input.review.object.metadata.annotations["scp.skcc.com/external-access-approved"] == "true"
    input.review.object.metadata.annotations["scp.skcc.com/approved-by"] != ""
}

# 운영 네임스페이스 확인
is_production_namespace(namespace) if {
    startswith(namespace, "prod-")
}

is_production_namespace(namespace) if {
    namespace in {"production", "prod", "live"}
}

# 승인된 도메인 확인
is_approved_domain(host) if {
    endswith(host, "service.example.internal")
}

is_approved_domain(host) if {
    endswith(host, ".skcc.com")
}

is_approved_domain(host) if {
    endswith(host, ".skcnc.com")
}

# IP가 허용된 CIDR 범위에 속하는지 확인 (간단한 접두어 매칭)
ip_in_allowed_cidrs(ip) if {
    some cidr in allowed_external_cidrs
    net.cidr_contains(cidr, ip)
}
