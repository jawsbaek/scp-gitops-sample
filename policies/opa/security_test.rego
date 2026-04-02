# 보안 정책 테스트
package scp.security_test

import data.scp.security
import future.keywords.in
import future.keywords.if

# ============================================================
# 테스트: 미승인 레지스트리 이미지 차단 (SCP-SEC-001)
# ============================================================

test_deny_unapproved_registry if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {"namespace": "app-ns", "name": "test-deploy", "annotations": {}},
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "app",
                "image": "docker.io/nginx:1.25",
                "securityContext": {},
            }],
        }}},
    }}}
    count(security.deny) > 0 with input as inp
}

test_allow_approved_registry if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {"namespace": "app-ns", "name": "test-deploy", "annotations": {}},
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "app",
                "image": "registry.example.com/myapp:v1.0.0",
                "securityContext": {},
            }],
        }}},
    }}}
    count(security.deny) == 0 with input as inp
}

test_allow_system_namespace if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {"namespace": "kube-system", "name": "coredns", "annotations": {}},
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "coredns",
                "image": "docker.io/coredns:1.11",
                "securityContext": {},
            }],
        }}},
    }}}
    count(security.deny) == 0 with input as inp
}

# ============================================================
# 테스트: latest 태그 사용 금지 (SCP-SEC-002)
# ============================================================

test_deny_latest_tag_in_prod if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {"namespace": "prod", "name": "test-deploy", "annotations": {}},
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "app",
                "image": "registry.example.com/myapp:latest",
                "securityContext": {},
            }],
        }}},
    }}}
    count(security.deny) > 0 with input as inp
}

test_deny_no_tag_in_prod if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {"namespace": "production", "name": "test-deploy", "annotations": {}},
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "app",
                "image": "registry.example.com/myapp",
                "securityContext": {},
            }],
        }}},
    }}}
    count(security.deny) > 0 with input as inp
}

test_allow_versioned_tag_in_prod if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {"namespace": "prod", "name": "test-deploy", "annotations": {}},
        "spec": {"template": {"spec": {
            "securityContext": {"runAsNonRoot": true},
            "containers": [{
                "name": "app",
                "image": "registry.example.com/myapp:v1.2.3",
                "securityContext": {"runAsNonRoot": true},
            }],
        }}},
    }}}
    # SCP-SEC-002 (latest 태그) 위반 없음 확인
    msgs := {msg | msg := security.deny[_]; contains(msg, "SCP-SEC-002")}
    count(msgs) == 0 with input as inp
}

# ============================================================
# 테스트: 권한 있는 컨테이너 차단 (SCP-SEC-003)
# ============================================================

test_deny_privileged_container if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {"namespace": "app-ns", "name": "test-deploy", "annotations": {}},
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "app",
                "image": "registry.example.com/myapp:v1.0.0",
                "securityContext": {"privileged": true},
            }],
        }}},
    }}}
    count(security.deny) > 0 with input as inp
}

test_allow_privileged_with_approval if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {
            "namespace": "app-ns",
            "name": "test-deploy",
            "annotations": {
                "scp.skcc.com/privileged-approved": "true",
                "scp.skcc.com/security-review-completed": "true",
            },
        },
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "app",
                "image": "registry.example.com/myapp:v1.0.0",
                "securityContext": {"privileged": true},
            }],
        }}},
    }}}
    count(security.deny) == 0 with input as inp
}

# ============================================================
# 테스트: root 사용자 실행 차단 (SCP-SEC-004)
# ============================================================

test_deny_root_user if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {"namespace": "app-ns", "name": "test-deploy", "annotations": {}},
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "app",
                "image": "registry.example.com/myapp:v1.0.0",
                "securityContext": {"runAsUser": 0},
            }],
        }}},
    }}}
    count(security.deny) > 0 with input as inp
}

# ============================================================
# 테스트: 호스트 네임스페이스 차단 (SCP-SEC-006)
# ============================================================

test_deny_host_pid if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {"namespace": "app-ns", "name": "test-deploy", "annotations": {}},
        "spec": {"template": {"spec": {
            "hostPID": true,
            "containers": [{
                "name": "app",
                "image": "registry.example.com/myapp:v1.0.0",
                "securityContext": {},
            }],
        }}},
    }}}
    count(security.deny) > 0 with input as inp
}

# ============================================================
# 테스트: 위험 capability 차단 (SCP-SEC-008)
# ============================================================

test_deny_dangerous_capability if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {"namespace": "app-ns", "name": "test-deploy", "annotations": {}},
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "app",
                "image": "registry.example.com/myapp:v1.0.0",
                "securityContext": {"capabilities": {"add": ["SYS_ADMIN"]}},
            }],
        }}},
    }}}
    count(security.deny) > 0 with input as inp
}
