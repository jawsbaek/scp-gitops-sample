# SCP 공통 헬퍼 라이브러리
# 여러 OPA 정책에서 공유하는 상수와 헬퍼 함수
package lib.scp

import future.keywords.in
import future.keywords.if

# 허용된 SCP 리전 (kr-west1, kr-east1만 허용 — SCP v2 제공 리전)
allowed_regions := {
    "kr-west1",   # SCP 서울 리전
    "kr-east1",   # SCP 부산 리전
}

# 승인된 컨테이너 레지스트리
allowed_registries := {
    "registry.example.com",      # SCP 내부 Harbor 레지스트리
    "service.example.internal",    # SCP 내부 컨테이너 레지스트리
}

# 시스템 네임스페이스 (정책 예외 적용)
system_namespaces := {
    "kube-system",
    "kube-public",
    "kube-node-lease",
    "argocd",
    "istio-system",
    "cert-manager",
    "external-secrets",
    "vault",
}

# 리전 허용 여부 확인
is_allowed_region(region) if region in allowed_regions

# 레지스트리 허용 여부 확인
is_allowed_registry(image) if {
    some registry in allowed_registries
    startswith(image, registry)
}
