# 비용 제어 정책 테스트
package scp.cost_control_test

import data.scp.cost_control
import future.keywords.in
import future.keywords.if

# ============================================================
# 테스트: GPU 리소스 요청 차단 (SCP-COST-001)
# ============================================================

test_deny_gpu_request_without_approval if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {
            "name": "ml-workload",
            "namespace": "ml",
            "annotations": {},
            "labels": {},
        },
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "trainer",
                "image": "registry.example.com/ml:v1",
                "resources": {"requests": {"nvidia.com/gpu": "1", "cpu": "4", "memory": "16Gi"}},
            }],
        }}},
    }}}
    count(cost_control.deny) > 0 with input as inp
}

test_allow_gpu_with_approval if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {
            "name": "ml-workload",
            "namespace": "ml",
            "annotations": {
                "scp.skcc.com/gpu-approved": "true",
                "scp.skcc.com/approved-by": "platform-team",
                "scp.skcc.com/approval-ticket": "TICKET-123",
            },
            "labels": {},
        },
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "trainer",
                "image": "registry.example.com/ml:v1",
                "resources": {"requests": {"nvidia.com/gpu": "1", "cpu": "4", "memory": "16Gi"}},
            }],
        }}},
    }}}
    msgs := {msg | msg := cost_control.deny[_]; contains(msg, "SCP-COST-001")}
    count(msgs) == 0 with input as inp
}

# ============================================================
# 테스트: 과도한 CPU 요청 차단 (SCP-COST-002)
# ============================================================

test_deny_excessive_cpu if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {
            "name": "big-cpu",
            "namespace": "app-ns",
            "annotations": {},
            "labels": {},
        },
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "app",
                "image": "registry.example.com/app:v1",
                "resources": {"requests": {"cpu": "32", "memory": "8Gi"}},
            }],
        }}},
    }}}
    count(cost_control.deny) > 0 with input as inp
}

test_allow_normal_cpu if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {
            "name": "normal-app",
            "namespace": "app-ns",
            "annotations": {},
            "labels": {},
        },
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "app",
                "image": "registry.example.com/app:v1",
                "resources": {"requests": {"cpu": "4", "memory": "8Gi"}},
            }],
        }}},
    }}}
    msgs := {msg | msg := cost_control.deny[_]; contains(msg, "SCP-COST-002")}
    count(msgs) == 0 with input as inp
}

# ============================================================
# 테스트: 과도한 메모리 요청 차단 (SCP-COST-003)
# ============================================================

test_deny_excessive_memory if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {
            "name": "big-mem",
            "namespace": "app-ns",
            "annotations": {},
            "labels": {},
        },
        "spec": {"template": {"spec": {
            "containers": [{
                "name": "app",
                "image": "registry.example.com/app:v1",
                "resources": {"requests": {"cpu": "4", "memory": "128Gi"}},
            }],
        }}},
    }}}
    count(cost_control.deny) > 0 with input as inp
}

# ============================================================
# 테스트: 과도한 PVC 스토리지 차단 (SCP-COST-005)
# ============================================================

test_deny_excessive_storage if {
    inp := {"review": {"object": {
        "kind": "PersistentVolumeClaim",
        "metadata": {
            "name": "huge-pvc",
            "namespace": "data-ns",
            "annotations": {},
            "labels": {},
        },
        "spec": {
            "storageClassName": "scp-block-storage",
            "resources": {"requests": {"storage": "1Ti"}},
        },
    }}}
    count(cost_control.deny) > 0 with input as inp
}

test_allow_normal_storage if {
    inp := {"review": {"object": {
        "kind": "PersistentVolumeClaim",
        "metadata": {
            "name": "normal-pvc",
            "namespace": "data-ns",
            "annotations": {},
            "labels": {},
        },
        "spec": {
            "storageClassName": "scp-block-storage",
            "resources": {"requests": {"storage": "100Gi"}},
        },
    }}}
    msgs := {msg | msg := cost_control.deny[_]; contains(msg, "SCP-COST-005")}
    count(msgs) == 0 with input as inp
}

# ============================================================
# 테스트: 비용 센터 레이블 강제 (SCP-COST-006)
# ============================================================

test_deny_missing_cost_center_in_prod if {
    inp := {
        "review": {
            "object": {
                "kind": "Deployment",
                "metadata": {
                    "name": "prod-deploy",
                    "namespace": "prod-ns",
                    "annotations": {},
                    "labels": {},
                },
                "spec": {"template": {"spec": {"containers": [{"name": "app", "image": "registry.example.com/app:v1"}]}}},
            },
            "namespace_labels": {"environment": "prod"},
        },
    }
    count(cost_control.deny) > 0 with input as inp
}

test_allow_cost_center_present if {
    inp := {
        "review": {
            "object": {
                "kind": "Deployment",
                "metadata": {
                    "name": "prod-deploy",
                    "namespace": "prod-ns",
                    "annotations": {},
                    "labels": {"scp.skcc.com/cost-center": "CC-12345"},
                },
                "spec": {"template": {"spec": {"containers": [{"name": "app", "image": "registry.example.com/app:v1"}]}}},
            },
            "namespace_labels": {"environment": "prod"},
        },
    }
    msgs := {msg | msg := cost_control.deny[_]; contains(msg, "SCP-COST-006")}
    count(msgs) == 0 with input as inp
}

# ============================================================
# 테스트: 과도한 레플리카 경고 (SCP-COST-W01)
# ============================================================

test_warn_excessive_replicas if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {
            "name": "overscaled-app",
            "namespace": "default",
            "annotations": {},
            "labels": {},
        },
        "spec": {
            "replicas": 15,
            "template": {"spec": {"containers": [{"name": "app", "image": "registry.example.com/app:v1"}]}},
        },
    }}}
    warns := cost_control.warn with input as inp
    some w in warns
    contains(w, "SCP-COST-W01")
}

test_no_warn_normal_replicas if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {
            "name": "normal-app",
            "namespace": "default",
            "annotations": {},
            "labels": {},
        },
        "spec": {
            "replicas": 10,
            "template": {"spec": {"containers": [{"name": "app", "image": "registry.example.com/app:v1"}]}},
        },
    }}}
    warns := cost_control.warn with input as inp
    count({w | w := warns[_]; contains(w, "SCP-COST-W01")}) == 0
}

# ============================================================
# 테스트: 대용량 PVC 스토리지 경고 (SCP-COST-W02)
# ============================================================

test_warn_large_pvc_storage if {
    inp := {"review": {"object": {
        "kind": "PersistentVolumeClaim",
        "metadata": {
            "name": "large-pvc",
            "namespace": "data-ns",
            "annotations": {},
            "labels": {},
        },
        "spec": {
            "storageClassName": "scp-block-storage",
            "resources": {"requests": {"storage": "200Gi"}},
        },
    }}}
    warns := cost_control.warn with input as inp
    some w in warns
    contains(w, "SCP-COST-W02")
}

test_no_warn_normal_pvc_storage if {
    inp := {"review": {"object": {
        "kind": "PersistentVolumeClaim",
        "metadata": {
            "name": "normal-pvc",
            "namespace": "data-ns",
            "annotations": {},
            "labels": {},
        },
        "spec": {
            "storageClassName": "scp-block-storage",
            "resources": {"requests": {"storage": "100Gi"}},
        },
    }}}
    warns := cost_control.warn with input as inp
    count({w | w := warns[_]; contains(w, "SCP-COST-W02")}) == 0
}

test_warn_pvc_boundary_exceeded if {
    inp := {"review": {"object": {
        "kind": "PersistentVolumeClaim",
        "metadata": {
            "name": "boundary-pvc",
            "namespace": "data-ns",
            "annotations": {},
            "labels": {},
        },
        "spec": {
            "storageClassName": "scp-block-storage",
            "resources": {"requests": {"storage": "101Gi"}},
        },
    }}}
    warns := cost_control.warn with input as inp
    some w in warns
    contains(w, "SCP-COST-W02")
}
