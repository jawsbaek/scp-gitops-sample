# 데이터 주권 정책 테스트
package scp.data_sovereignty_test

import data.scp.data_sovereignty
import future.keywords.in
import future.keywords.if

# ============================================================
# 테스트: 데이터 리전 어노테이션 강제 (SCP-DS-001)
# ============================================================

test_deny_missing_data_region_annotation if {
    inp := {"review": {"object": {
        "kind": "PersistentVolumeClaim",
        "metadata": {
            "name": "test-pvc",
            "namespace": "data-store",
            "annotations": {},
            "labels": {},
        },
        "spec": {"storageClassName": "scp-block-storage", "resources": {"requests": {"storage": "10Gi"}}},
    }}}
    count(data_sovereignty.deny) > 0 with input as inp
}

test_allow_with_data_region_annotation if {
    inp := {"review": {"object": {
        "kind": "PersistentVolumeClaim",
        "metadata": {
            "name": "test-pvc",
            "namespace": "data-store",
            "annotations": {"scp.skcc.com/data-region": "kr-central-1"},
            "labels": {},
        },
        "spec": {"storageClassName": "scp-block-storage", "resources": {"requests": {"storage": "10Gi"}}},
    }}}
    # SCP-DS-001은 통과 (리전 어노테이션 있음)
    msgs := {msg | msg := data_sovereignty.deny[_]; contains(msg, "SCP-DS-001")}
    count(msgs) == 0 with input as inp
}

# ============================================================
# 테스트: 미허용 리전 차단 (SCP-DS-002)
# ============================================================

test_deny_unapproved_region if {
    inp := {"review": {"object": {
        "kind": "PersistentVolumeClaim",
        "metadata": {
            "name": "test-pvc",
            "namespace": "data-store",
            "annotations": {"scp.skcc.com/data-region": "us-east-1"},
            "labels": {},
        },
        "spec": {"storageClassName": "scp-block-storage", "resources": {"requests": {"storage": "10Gi"}}},
    }}}
    count(data_sovereignty.deny) > 0 with input as inp
}

test_allow_kr_central_1 if {
    inp := {"review": {"object": {
        "kind": "PersistentVolumeClaim",
        "metadata": {
            "name": "test-pvc",
            "namespace": "default",
            "annotations": {"scp.skcc.com/data-region": "kr-central-1"},
            "labels": {},
        },
        "spec": {"storageClassName": "scp-block-storage", "resources": {"requests": {"storage": "10Gi"}}},
    }}}
    msgs := {msg | msg := data_sovereignty.deny[_]; contains(msg, "SCP-DS-002")}
    count(msgs) == 0 with input as inp
}

# ============================================================
# 테스트: 잘못된 데이터 분류 값 차단 (SCP-DS-004)
# ============================================================

test_deny_invalid_classification if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {
            "name": "test-deploy",
            "namespace": "default",
            "annotations": {},
            "labels": {"scp.skcc.com/data-classification": "unknown"},
        },
        "spec": {"template": {"spec": {"containers": [{"name": "app", "image": "registry.example.com/app:v1"}]}}},
    }}}
    count(data_sovereignty.deny) > 0 with input as inp
}

test_allow_valid_classification if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {
            "name": "test-deploy",
            "namespace": "default",
            "annotations": {},
            "labels": {"scp.skcc.com/data-classification": "internal"},
        },
        "spec": {"template": {"spec": {"containers": [{"name": "app", "image": "registry.example.com/app:v1"}]}}},
    }}}
    msgs := {msg | msg := data_sovereignty.deny[_]; contains(msg, "SCP-DS-004")}
    count(msgs) == 0 with input as inp
}

# ============================================================
# 테스트: 고민감 데이터 암호화 강제 (SCP-DS-005)
# ============================================================

test_deny_high_sensitivity_without_encryption if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {
            "name": "test-deploy",
            "namespace": "default",
            "annotations": {},
            "labels": {"scp.skcc.com/data-classification": "restricted"},
        },
        "spec": {"template": {"spec": {"containers": [{"name": "app", "image": "registry.example.com/app:v1"}]}}},
    }}}
    count(data_sovereignty.deny) > 0 with input as inp
}

test_allow_high_sensitivity_with_encryption if {
    inp := {"review": {"object": {
        "kind": "Deployment",
        "metadata": {
            "name": "test-deploy",
            "namespace": "default",
            "annotations": {"scp.skcc.com/encryption-at-rest": "true"},
            "labels": {"scp.skcc.com/data-classification": "restricted"},
        },
        "spec": {"template": {"spec": {"containers": [{"name": "app", "image": "registry.example.com/app:v1"}]}}},
    }}}
    msgs := {msg | msg := data_sovereignty.deny[_]; contains(msg, "SCP-DS-005")}
    count(msgs) == 0 with input as inp
}

# ============================================================
# 테스트: 주권 데이터 전용 스토리지 (SCP-DS-008)
# ============================================================

test_deny_sovereign_data_wrong_storage_class if {
    inp := {"review": {"object": {
        "kind": "PersistentVolumeClaim",
        "metadata": {
            "name": "test-pvc",
            "namespace": "default",
            "annotations": {
                "scp.skcc.com/data-classification": "sovereign",
                "scp.skcc.com/data-region": "kr-central-1",
            },
            "labels": {},
        },
        "spec": {"storageClassName": "standard", "resources": {"requests": {"storage": "10Gi"}}},
    }}}
    count(data_sovereignty.deny) > 0 with input as inp
}

test_allow_sovereign_data_correct_storage_class if {
    inp := {"review": {"object": {
        "kind": "PersistentVolumeClaim",
        "metadata": {
            "name": "test-pvc",
            "namespace": "default",
            "annotations": {
                "scp.skcc.com/data-classification": "sovereign",
                "scp.skcc.com/data-region": "kr-central-1",
            },
            "labels": {},
        },
        "spec": {"storageClassName": "scp-sovereign-block-storage", "resources": {"requests": {"storage": "10Gi"}}},
    }}}
    msgs := {msg | msg := data_sovereignty.deny[_]; contains(msg, "SCP-DS-008")}
    count(msgs) == 0 with input as inp
}
