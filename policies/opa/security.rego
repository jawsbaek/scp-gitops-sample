# 역할: Terraform Plan Conftest 전용 정책
# 런타임 K8s 정책은 policies/kyverno/ 참조 (Kyverno ClusterPolicy)
# 이 파일의 규칙은 CI에서 tofu plan JSON 출력에만 적용됩니다.
#
# 보안 정책 - 컨테이너 보안 강제
# OPA Gatekeeper 정책: 서명된 이미지 요구, 권한 있는 컨테이너 거부
package scp.security

import future.keywords.in
import future.keywords.if
import future.keywords.contains

# ============================================================
# 정책 메타데이터
# ============================================================
# 정책명: scp-security-policy
# 버전: v1.0.0
# 목적: SCP 클러스터 보안 강화 - 이미지 무결성, 권한 제어

# ============================================================
# 승인된 컨테이너 레지스트리 — data.lib.scp.allowed_registries 위임
# 시스템 네임스페이스 — data.lib.scp.system_namespaces 위임
# ============================================================

# ============================================================
# 위반 감지 규칙
# ============================================================

# 규칙 1: 미승인 레지스트리 이미지 차단
deny[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet", "DaemonSet", "Job", "CronJob"}

    namespace := get_namespace(input.review.object)
    not namespace in data.lib.scp.system_namespaces

    containers := get_all_containers(input.review.object)
    some container in containers

    image := container.image
    not is_approved_registry(image)

    msg := sprintf(
        "[SCP-SEC-001] 미승인 레지스트리 이미지 차단: 컨테이너 '%s'의 이미지 '%s'는 허용된 레지스트리에서 가져와야 합니다. (허용: %v)",
        [container.name, image, data.lib.scp.allowed_registries]
    )
}

# 규칙 2: latest 태그 사용 금지 (운영 환경)
deny[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet"}

    namespace := get_namespace(input.review.object)
    is_production_namespace(namespace)

    containers := get_all_containers(input.review.object)
    some container in containers

    image := container.image
    is_latest_tag(image)

    msg := sprintf(
        "[SCP-SEC-002] 운영 환경 latest 태그 차단: 컨테이너 '%s'의 이미지 '%s'에 'latest' 태그를 사용할 수 없습니다. 정확한 버전 태그를 사용하세요.",
        [container.name, image]
    )
}

# 규칙 3: 권한 있는(Privileged) 컨테이너 차단
deny[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet", "DaemonSet"}

    containers := get_all_containers(input.review.object)
    some container in containers

    container.securityContext.privileged == true

    not has_privileged_approval

    msg := sprintf(
        "[SCP-SEC-003] 권한 있는 컨테이너 차단: 컨테이너 '%s'가 privileged 모드를 요청했습니다. 승인 어노테이션 필요: 'scp.skcc.com/privileged-approved: true'",
        [container.name]
    )
}

# 규칙 4: root 사용자 실행 차단
deny[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet"}

    namespace := get_namespace(input.review.object)
    not namespace in data.lib.scp.system_namespaces

    containers := get_all_containers(input.review.object)
    some container in containers

    # runAsUser: 0 (root) 명시적 설정
    container.securityContext.runAsUser == 0

    msg := sprintf(
        "[SCP-SEC-004] root 사용자 실행 차단: 컨테이너 '%s'가 root(UID 0)로 실행을 시도합니다. non-root 사용자를 사용하세요.",
        [container.name]
    )
}

# 규칙 5: runAsNonRoot 강제 (운영 환경)
deny[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet"}

    namespace := get_namespace(input.review.object)
    is_production_namespace(namespace)

    pod_spec := get_pod_spec(input.review.object)
    not pod_spec.securityContext.runAsNonRoot == true

    containers := get_containers(input.review.object)
    some container in containers
    not container.securityContext.runAsNonRoot == true

    msg := sprintf(
        "[SCP-SEC-005] runAsNonRoot 미설정: '%s' 워크로드에 runAsNonRoot: true가 필요합니다 (운영 환경).",
        [input.review.object.metadata.name]
    )
}

# 규칙 6: 호스트 네임스페이스 사용 차단
deny[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet", "DaemonSet"}

    pod_spec := get_pod_spec(input.review.object)
    pod_spec.hostPID == true

    msg := sprintf(
        "[SCP-SEC-006] 호스트 PID 네임스페이스 차단: '%s'가 hostPID: true를 사용하려 합니다.",
        [input.review.object.metadata.name]
    )
}

deny[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet", "DaemonSet"}

    pod_spec := get_pod_spec(input.review.object)
    pod_spec.hostNetwork == true

    not has_host_network_approval

    msg := sprintf(
        "[SCP-SEC-007] 미승인 호스트 네트워크 차단: '%s'가 hostNetwork: true를 사용하려 합니다. 승인 어노테이션 필요.",
        [input.review.object.metadata.name]
    )
}

# 규칙 7: 위험한 capability 추가 차단
deny[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet", "DaemonSet"}

    containers := get_all_containers(input.review.object)
    some container in containers

    dangerous_capabilities := {"NET_ADMIN", "SYS_ADMIN", "SYS_PTRACE", "SYS_MODULE", "DAC_OVERRIDE"}
    some cap in container.securityContext.capabilities.add
    cap in dangerous_capabilities

    msg := sprintf(
        "[SCP-SEC-008] 위험한 Linux Capability 차단: 컨테이너 '%s'가 '%s' capability를 추가하려 합니다.",
        [container.name, cap]
    )
}

# 규칙 8: 읽기 전용 루트 파일시스템 권장 (운영 환경 경고)
warn[msg] {
    input.review.object.kind in {"Deployment", "StatefulSet"}

    namespace := get_namespace(input.review.object)
    is_production_namespace(namespace)

    containers := get_containers(input.review.object)
    some container in containers

    not container.securityContext.readOnlyRootFilesystem == true

    msg := sprintf(
        "[SCP-SEC-009] 경고: 컨테이너 '%s'에 readOnlyRootFilesystem: true 설정을 권장합니다 (보안 강화).",
        [container.name]
    )
}

# ============================================================
# 헬퍼 함수
# ============================================================

# 승인된 레지스트리 확인 (data.lib.scp.allowed_registries 참조)
is_approved_registry(image) if {
    some registry in data.lib.scp.allowed_registries
    startswith(image, registry)
}

# latest 태그 확인
is_latest_tag(image) if {
    endswith(image, ":latest")
}

is_latest_tag(image) if {
    not contains(image, ":")
}

# 운영 네임스페이스 확인
is_production_namespace(namespace) if {
    startswith(namespace, "prod-")
}

is_production_namespace("production")
is_production_namespace("prod")

# 네임스페이스 추출
get_namespace(obj) := obj.metadata.namespace if {
    obj.metadata.namespace != ""
} else := "default"

# 파드 스펙 추출
get_pod_spec(obj) := obj.spec if {
    obj.kind == "Pod"
}
get_pod_spec(obj) := obj.spec.template.spec if {
    obj.kind in {"Deployment", "StatefulSet", "DaemonSet", "Job"}
}

# 모든 컨테이너 추출 (init 포함)
get_all_containers(obj) := containers if {
    pod_spec := get_pod_spec(obj)
    init_containers := object.get(pod_spec, "initContainers", [])
    containers := array.concat(pod_spec.containers, init_containers)
}

# 일반 컨테이너만 추출
get_containers(obj) := get_pod_spec(obj).containers

# 승인 어노테이션 확인
has_privileged_approval if {
    input.review.object.metadata.annotations["scp.skcc.com/privileged-approved"] == "true"
    input.review.object.metadata.annotations["scp.skcc.com/security-review-completed"] == "true"
}

has_host_network_approval if {
    input.review.object.metadata.annotations["scp.skcc.com/host-network-approved"] == "true"
}
