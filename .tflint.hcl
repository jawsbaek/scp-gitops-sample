# TFLint 설정 파일
# SCP GitOps 프로젝트 표준 린트 규칙

# 미사용 변수 선언 경고 활성화
# 데드 코드 방지 및 코드 품질 유지를 위해 미사용 변수를 검출합니다
rule "terraform_unused_declarations" {
  enabled = true
}
