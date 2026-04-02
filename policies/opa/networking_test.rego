# 네트워킹 정책 테스트
package scp.networking_test

import data.scp.networking
import future.keywords.in
import future.keywords.if

# ============================================================
# 테스트: 미승인 LoadBalancer 서비스 차단 (SCP-NET-001)
# ============================================================

test_deny_unapproved_loadbalancer if {
    inp := {"review": {"object": {
        "kind": "Service",
        "metadata": {
            "name": "my-custom-lb",
            "namespace": "app-ns",
            "annotations": {},
            "labels": {},
        },
        "spec": {"type": "LoadBalancer"},
    }}}
    count(networking.deny) > 0 with input as inp
}

test_allow_approved_loadbalancer_name if {
    inp := {"review": {"object": {
        "kind": "Service",
        "metadata": {
            "name": "scp-ingress-lb",
            "namespace": "ingress",
            "annotations": {},
            "labels": {},
        },
        "spec": {"type": "LoadBalancer"},
    }}}
    msgs := {msg | msg := networking.deny[_]; contains(msg, "SCP-NET-001")}
    count(msgs) == 0 with input as inp
}

test_allow_loadbalancer_with_approval if {
    inp := {"review": {"object": {
        "kind": "Service",
        "metadata": {
            "name": "my-custom-lb",
            "namespace": "app-ns",
            "annotations": {
                "scp.skcc.com/external-access-approved": "true",
                "scp.skcc.com/approved-by": "platform-team",
            },
            "labels": {},
        },
        "spec": {"type": "LoadBalancer"},
    }}}
    msgs := {msg | msg := networking.deny[_]; contains(msg, "SCP-NET-001")}
    count(msgs) == 0 with input as inp
}

# ============================================================
# 테스트: NodePort 운영 환경 차단 (SCP-NET-003)
# ============================================================

test_deny_nodeport_in_prod if {
    inp := {"review": {"object": {
        "kind": "Service",
        "metadata": {
            "name": "my-nodeport-svc",
            "namespace": "prod",
            "annotations": {},
            "labels": {},
        },
        "spec": {"type": "NodePort"},
    }}}
    count(networking.deny) > 0 with input as inp
}

test_allow_nodeport_in_dev if {
    inp := {"review": {"object": {
        "kind": "Service",
        "metadata": {
            "name": "my-nodeport-svc",
            "namespace": "dev-app",
            "annotations": {},
            "labels": {},
        },
        "spec": {"type": "NodePort"},
    }}}
    msgs := {msg | msg := networking.deny[_]; contains(msg, "SCP-NET-003")}
    count(msgs) == 0 with input as inp
}

# ============================================================
# 테스트: 인그레스 도메인 검증 (SCP-NET-004)
# ============================================================

test_deny_unapproved_ingress_domain if {
    inp := {"review": {"object": {
        "kind": "Ingress",
        "metadata": {
            "name": "test-ingress",
            "namespace": "app-ns",
            "annotations": {},
            "labels": {},
        },
        "spec": {"rules": [{"host": "app.external-domain.com"}]},
    }}}
    count(networking.deny) > 0 with input as inp
}

test_allow_scp_internal_domain if {
    inp := {"review": {"object": {
        "kind": "Ingress",
        "metadata": {
            "name": "test-ingress",
            "namespace": "app-ns",
            "annotations": {},
            "labels": {},
        },
        "spec": {"rules": [{"host": "service.example.internal"}]},
    }}}
    msgs := {msg | msg := networking.deny[_]; contains(msg, "SCP-NET-004")}
    count(msgs) == 0 with input as inp
}

test_allow_skcc_domain if {
    inp := {"review": {"object": {
        "kind": "Ingress",
        "metadata": {
            "name": "test-ingress",
            "namespace": "app-ns",
            "annotations": {},
            "labels": {},
        },
        "spec": {"rules": [{"host": "app.skcc.com"}]},
    }}}
    msgs := {msg | msg := networking.deny[_]; contains(msg, "SCP-NET-004")}
    count(msgs) == 0 with input as inp
}

# ============================================================
# 테스트: 네트워크 정책 레이블 경고 (SCP-NET-005)
# ============================================================

test_warn_namespace_without_network_policy if {
    inp := {"review": {"object": {
        "kind": "Namespace",
        "metadata": {
            "name": "test-ns",
            "annotations": {},
            "labels": {},
        },
    }}}
    count(networking.warn) > 0 with input as inp
}

test_no_warn_namespace_with_network_policy if {
    inp := {"review": {"object": {
        "kind": "Namespace",
        "metadata": {
            "name": "test-ns",
            "annotations": {},
            "labels": {"network-policy": "enabled"},
        },
    }}}
    count(networking.warn) == 0 with input as inp
}
