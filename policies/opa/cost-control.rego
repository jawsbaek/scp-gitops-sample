# 비용 제어 정책 - 고성능 인스턴스 생성 제어
# OPA Gatekeeper 정책: 승인 없이 HPC/GPU 인스턴스 및 과도한 리소스 요청 차단
package scp.cost_control

import future.keywords.in
import future.keywords.if
import future.keywords.contains

# ============================================================
# 정책 메타데이터
# ============================================================
# 정책명: scp-cost-control-policy
# 버전: v1.0.0
# 목적: SCP 클라우드 비용 최적화 및 과도한 리소스 사용 방지

# ============================================================
# 고성능 인스턴스 타입 목록 (제한 대상)
# ============================================================
# GPU 인스턴스 (SCP GPU 클러스터)
gpu_instance_types := {
    "gpu-v100-large",
    "gpu-v100-xlarge",
    "gpu-a100-large",
    "gpu-a100-xlarge",
    "gpu-a100-2xlarge",
    "hpc-memory-large",
    "hpc-compute-xlarge",
}

# 금지된 GPU 리소스 키
gpu_resource_keys := {
    "nvidia.com/gpu",
    "amd.com/gpu",
    "intel.com/gpu",
}

# ============================================================
# 리소스 한도 기준값
# ============================================================

# CPU 최대 허용값 (코어 수)
max_cpu_without_approval := 16

# 메모리 최대 허용값 (GiB)
max_memory_gb_without_approval := 64

# 단일 파드 최대 허용 스토리지 (GiB)
max_storage_gb_without_approval := 500

# ============================================================
# 위반 감지 규칙
# ============================================================

# 규칙 1: GPU 리소스 요청 차단
deny[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet", "DaemonSet", "Job", "CronJob"}

    containers := get_containers(input.review.object)
    some container in containers

    some gpu_key in gpu_resource_keys
    container.resources.requests[gpu_key]

    not has_gpu_approval

    msg := sprintf(
        "[SCP-COST-001] 미승인 GPU 리소스 요청 차단: 컨테이너 '%s'가 GPU('%s')를 요청했습니다. 플랫폼팀 승인 어노테이션 필요: 'scp.skcc.com/gpu-approved: true'",
        [container.name, gpu_key]
    )
}

# 규칙 2: 과도한 CPU 요청 차단
deny[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet"}

    containers := get_containers(input.review.object)
    some container in containers

    cpu_request := container.resources.requests.cpu
    cpu_cores := parse_cpu(cpu_request)
    cpu_cores > max_cpu_without_approval

    not has_hpc_approval

    msg := sprintf(
        "[SCP-COST-002] 과도한 CPU 요청 차단: 컨테이너 '%s'가 %v 코어를 요청했습니다 (최대 허용: %v 코어). 승인 어노테이션: 'scp.skcc.com/hpc-approved: true'",
        [container.name, cpu_cores, max_cpu_without_approval]
    )
}

# 규칙 3: 과도한 메모리 요청 차단
deny[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet"}

    containers := get_containers(input.review.object)
    some container in containers

    memory_request := container.resources.requests.memory
    memory_gb := parse_memory_gb(memory_request)
    memory_gb > max_memory_gb_without_approval

    not has_hpc_approval

    msg := sprintf(
        "[SCP-COST-003] 과도한 메모리 요청 차단: 컨테이너 '%s'가 %vGi를 요청했습니다 (최대 허용: %vGi). 승인 어노테이션 필요.",
        [container.name, memory_gb, max_memory_gb_without_approval]
    )
}

# 규칙 4: 리소스 제한 없는 컨테이너 경고 (운영 환경)
warn[msg] {
    input.review.object.kind in {"Pod", "Deployment", "StatefulSet"}

    is_production_or_staging

    containers := get_containers(input.review.object)
    some container in containers

    not container.resources.limits.cpu

    msg := sprintf(
        "[SCP-COST-004] 경고: 컨테이너 '%s'에 CPU 제한이 설정되지 않았습니다. 비용 초과 및 노이지 네이버 문제가 발생할 수 있습니다.",
        [container.name]
    )
}

# 규칙 5: 과도한 PVC 스토리지 요청 차단
deny[msg] {
    input.review.object.kind == "PersistentVolumeClaim"

    storage_request := input.review.object.spec.resources.requests.storage
    storage_gb := parse_storage_gb(storage_request)
    storage_gb > max_storage_gb_without_approval

    not has_large_storage_approval

    msg := sprintf(
        "[SCP-COST-005] 과도한 스토리지 요청 차단: PVC '%s'가 %vGi를 요청했습니다 (최대: %vGi). 승인 어노테이션: 'scp.skcc.com/large-storage-approved: true'",
        [input.review.object.metadata.name, storage_gb, max_storage_gb_without_approval]
    )
}

# 규칙 6: 비용 센터 레이블 강제 (운영 환경)
deny[msg] {
    input.review.object.kind in {"Namespace", "Deployment", "StatefulSet"}

    is_production_or_staging

    not input.review.object.metadata.labels["scp.skcc.com/cost-center"]

    msg := sprintf(
        "[SCP-COST-006] 비용 센터 레이블 누락: '%s'에 'scp.skcc.com/cost-center' 레이블이 필요합니다 (운영/스테이징 환경).",
        [input.review.object.metadata.name]
    )
}

# ============================================================
# 헬퍼 함수
# ============================================================

# GPU 승인 어노테이션 확인
has_gpu_approval if {
    input.review.object.metadata.annotations["scp.skcc.com/gpu-approved"] == "true"
    input.review.object.metadata.annotations["scp.skcc.com/approved-by"] != ""
    input.review.object.metadata.annotations["scp.skcc.com/approval-ticket"] != ""
}

# HPC 승인 어노테이션 확인
has_hpc_approval if {
    input.review.object.metadata.annotations["scp.skcc.com/hpc-approved"] == "true"
    input.review.object.metadata.annotations["scp.skcc.com/approved-by"] != ""
}

# 대용량 스토리지 승인
has_large_storage_approval if {
    input.review.object.metadata.annotations["scp.skcc.com/large-storage-approved"] == "true"
}

# 컨테이너 목록 추출
get_containers(obj) := containers if {
    obj.kind == "Pod"
    containers := obj.spec.containers
}

get_containers(obj) := containers if {
    obj.kind in {"Deployment", "StatefulSet", "DaemonSet"}
    containers := obj.spec.template.spec.containers
}

get_containers(obj) := containers if {
    obj.kind in {"Job", "CronJob"}
    containers := obj.spec.template.spec.containers
}

# 네임스페이스 추출
get_namespace(obj) := obj.metadata.namespace if {
    obj.metadata.namespace != ""
} else := "default"

# 운영/스테이징 환경 확인 (네임스페이스 environment 레이블 기반)
# 독립 환경 아키텍처: 각 클러스터의 네임스페이스에 environment 레이블 설정
is_production_or_staging if {
    input.review.namespace_labels["environment"] in {"prod", "staging"}
}

# CPU 파싱 (코어 수로 변환)
parse_cpu(cpu) := cores if {
    endswith(cpu, "m")
    millicores := to_number(trim_suffix(cpu, "m"))
    cores := millicores / 1000
}

parse_cpu(cpu) := to_number(cpu) if {
    not endswith(cpu, "m")
}

# 메모리 파싱 (GiB로 변환)
parse_memory_gb(memory) := gb if {
    endswith(memory, "Gi")
    gb := to_number(trim_suffix(memory, "Gi"))
}

parse_memory_gb(memory) := gb if {
    endswith(memory, "Mi")
    mb := to_number(trim_suffix(memory, "Mi"))
    gb := mb / 1024
}

parse_memory_gb(memory) := gb if {
    endswith(memory, "G")
    gb := to_number(trim_suffix(memory, "G"))
}

# 스토리지 파싱 (GiB로 변환)
parse_storage_gb(storage) := gb if {
    endswith(storage, "Gi")
    gb := to_number(trim_suffix(storage, "Gi"))
}

parse_storage_gb(storage) := gb if {
    endswith(storage, "Ti")
    tb := to_number(trim_suffix(storage, "Ti"))
    gb := tb * 1024
}

# ============================================================
# 경고 규칙 (비용 최적화 권고)
# ============================================================

# 규칙: 과도한 레플리카 수 경고 (10개 초과)
warn[msg] {
    input.review.object.kind in {"Deployment", "StatefulSet"}

    replicas := input.review.object.spec.replicas
    replicas > 10

    msg := sprintf(
        "[SCP-COST-W01] 과도한 레플리카 경고: '%s'의 레플리카 수(%d)가 10개를 초과합니다. 비용 영향을 검토하세요.",
        [input.review.object.metadata.name, replicas]
    )
}

# 규칙: 과도한 스토리지 요청 경고 (100Gi 초과)
warn[msg] {
    input.review.object.kind == "PersistentVolumeClaim"

    storage_str := input.review.object.spec.resources.requests.storage
    # Gi 단위 파싱 (예: "150Gi" → 150)
    endswith(storage_str, "Gi")
    storage_num := to_number(trim_suffix(storage_str, "Gi"))
    storage_num > 100

    msg := sprintf(
        "[SCP-COST-W02] 대용량 스토리지 경고: PVC '%s'의 스토리지 요청(%s)이 100Gi를 초과합니다. 승인이 필요합니다.",
        [input.review.object.metadata.name, storage_str]
    )
}
