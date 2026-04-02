# 데이터 주권 정책 - SCP Sovereign Cloud 준수
# OPA Gatekeeper 정책: KR 리전 전용 데이터 주권 정책 강제
package scp.data_sovereignty

import future.keywords.in
import future.keywords.if
import future.keywords.contains

# ============================================================
# 정책 메타데이터
# ============================================================
# 정책명: scp-data-sovereignty-policy
# 버전: v1.0.0
# 목적: SCP Sovereign Cloud - 한국 데이터 주권 법규 준수
#       (클라우드컴퓨팅법, 개인정보보호법, 전자금융거래법)
# 참고: SKC&C Sovereign Cloud Platform 데이터 거버넌스 정책 v2.0

# ============================================================
# 데이터 주권 정책 설정
# ============================================================

# 허용된 SCP 리전 — data.lib.scp.allowed_regions 위임 (kr-west1, kr-east1)

# 데이터 분류 레이블 필수 카테고리
required_data_classification_values := {
    "public",           # 공개 데이터
    "internal",         # 내부 데이터
    "confidential",     # 기밀 데이터
    "restricted",       # 제한 데이터 (개인정보 등)
    "sovereign",        # 주권 데이터 (정부/금융)
}

# 고위험 데이터 분류 (추가 제어 필요)
high_sensitivity_classifications := {
    "restricted",
    "sovereign",
}

# ============================================================
# 위반 감지 규칙
# ============================================================

# 규칙 1: 데이터 리전 어노테이션 강제 (PVC/StatefulSet)
deny[msg] {
    input.review.object.kind in {"PersistentVolumeClaim", "StatefulSet"}

    # 데이터 분류 어노테이션 확인
    annotations := input.review.object.metadata.annotations
    not annotations["scp.skcc.com/data-region"]

    msg := sprintf(
        "[SCP-DS-001] 데이터 리전 어노테이션 누락: '%s' (%s)에 'scp.skcc.com/data-region' 어노테이션이 필요합니다. 허용 값: %v",
        [input.review.object.metadata.name, input.review.object.kind, data.lib.scp.allowed_regions]
    )
}

# 규칙 2: 허용되지 않은 리전 데이터 저장 차단
deny[msg] {
    input.review.object.kind in {"PersistentVolumeClaim", "StatefulSet"}

    data_region := input.review.object.metadata.annotations["scp.skcc.com/data-region"]
    not data_region in data.lib.scp.allowed_regions

    msg := sprintf(
        "[SCP-DS-002] 미허용 데이터 리전 차단: '%s'의 데이터 리전 '%s'은 허용되지 않습니다. SCP 주권 클라우드는 한국 리전(%v)에서만 데이터를 저장해야 합니다.",
        [input.review.object.metadata.name, data_region, data.lib.scp.allowed_regions]
    )
}

# 규칙 3: 데이터 분류 레이블 강제
deny[msg] {
    input.review.object.kind in {"PersistentVolumeClaim", "Deployment", "StatefulSet", "ConfigMap", "Secret"}

    is_data_namespace

    not input.review.object.metadata.labels["scp.skcc.com/data-classification"]

    msg := sprintf(
        "[SCP-DS-003] 데이터 분류 레이블 누락: '%s'에 'scp.skcc.com/data-classification' 레이블이 필요합니다. 허용 값: %v",
        [input.review.object.metadata.name, required_data_classification_values]
    )
}

# 규칙 4: 잘못된 데이터 분류 값 차단
deny[msg] {
    classification := input.review.object.metadata.labels["scp.skcc.com/data-classification"]
    not classification in required_data_classification_values

    msg := sprintf(
        "[SCP-DS-004] 잘못된 데이터 분류 값: '%s'. 허용된 값: %v",
        [classification, required_data_classification_values]
    )
}

# 규칙 5: 고민감 데이터 추가 보안 제어
deny[msg] {
    input.review.object.kind in {"Deployment", "StatefulSet"}

    classification := input.review.object.metadata.labels["scp.skcc.com/data-classification"]
    classification in high_sensitivity_classifications

    # 암호화 어노테이션 확인
    not input.review.object.metadata.annotations["scp.skcc.com/encryption-at-rest"] == "true"

    msg := sprintf(
        "[SCP-DS-005] 고민감 데이터 암호화 누락: '%s' (분류: %s)는 저장 시 암호화가 필요합니다. 어노테이션: 'scp.skcc.com/encryption-at-rest: true'",
        [input.review.object.metadata.name, classification]
    )
}

# 규칙 6: 개인정보 처리 워크로드 DPA 준수 확인
deny[msg] {
    input.review.object.kind in {"Deployment", "StatefulSet"}

    # 개인정보 처리 레이블 확인
    input.review.object.metadata.labels["scp.skcc.com/processes-personal-data"] == "true"

    # DPA (Data Processing Agreement) 참조 누락
    not input.review.object.metadata.annotations["scp.skcc.com/dpa-reference"]

    msg := sprintf(
        "[SCP-DS-006] DPA 참조 누락: '%s}는 개인정보를 처리하므로 'scp.skcc.com/dpa-reference' 어노테이션에 DPA 문서 ID를 명시해야 합니다 (개인정보보호법 준수).",
        [input.review.object.metadata.name]
    )
}

# 규칙 7: 해외 전송 차단 (sovereign 데이터)
deny[msg] {
    input.review.object.kind == "Service"

    # 서비스 어노테이션에 데이터 분류 확인
    classification := input.review.object.metadata.annotations["scp.skcc.com/data-classification"]
    classification in high_sensitivity_classifications

    # 외부 엔드포인트 어노테이션 확인
    input.review.object.metadata.annotations["scp.skcc.com/external-endpoint"] == "true"

    # 국내 전용 승인 없는 경우
    not input.review.object.metadata.annotations["scp.skcc.com/domestic-only"] == "true"

    msg := sprintf(
        "[SCP-DS-007] 주권 데이터 해외 전송 차단: 서비스 '%s' (분류: %s)는 해외 엔드포인트로 노출할 수 없습니다. 국내 전용 서비스로 표시하려면 'scp.skcc.com/domestic-only: true' 어노테이션을 추가하세요.",
        [input.review.object.metadata.name, classification]
    )
}

# 규칙 8: 스토리지 클래스 검증 (sovereign 데이터는 전용 스토리지 사용)
deny[msg] {
    input.review.object.kind == "PersistentVolumeClaim"

    classification := input.review.object.metadata.annotations["scp.skcc.com/data-classification"]
    classification == "sovereign"

    storage_class := input.review.object.spec.storageClassName
    not is_sovereign_storage_class(storage_class)

    msg := sprintf(
        "[SCP-DS-008] 주권 데이터 전용 스토리지 미사용: PVC '%s' (분류: sovereign)는 SCP 주권 스토리지 클래스를 사용해야 합니다. (scp-sovereign-block-storage, scp-sovereign-object-storage)",
        [input.review.object.metadata.name]
    )
}

# 규칙 9: 감사 로깅 활성화 강제 (restricted/sovereign)
deny[msg] {
    input.review.object.kind in {"Deployment", "StatefulSet"}

    classification := input.review.object.metadata.labels["scp.skcc.com/data-classification"]
    classification in high_sensitivity_classifications

    not input.review.object.metadata.annotations["scp.skcc.com/audit-logging"] == "enabled"

    msg := sprintf(
        "[SCP-DS-009] 감사 로깅 미활성화: '%s' (분류: %s)에 감사 로깅이 필요합니다. 어노테이션: 'scp.skcc.com/audit-logging: enabled'",
        [input.review.object.metadata.name, classification]
    )
}

# ============================================================
# 헬퍼 함수
# ============================================================

# 데이터 관련 네임스페이스 확인
# 레이블 기반: 네임스페이스에 data-tier="true" 레이블 설정 시 데이터 정책 적용
is_data_namespace if {
    input.review.namespace_labels["data-tier"] == "true"
}

# data- 프리픽스 네임스페이스 (하위 호환)
is_data_namespace if {
    startswith(input.review.object.metadata.namespace, "data-")
}

# 고정 데이터 네임스페이스 (직접 지정)
is_data_namespace if {
    input.review.object.metadata.namespace in {"database", "storage", "analytics"}
}

# 주권 스토리지 클래스 확인
is_sovereign_storage_class(sc) if {
    sc in {
        "scp-sovereign-block-storage",
        "scp-sovereign-block-storage-retain",
        "scp-sovereign-object-storage",
    }
}

# 네임스페이스 추출
get_namespace(obj) := obj.metadata.namespace if {
    obj.metadata.namespace != ""
} else := "default"
