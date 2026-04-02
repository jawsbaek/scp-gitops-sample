## 개요

<!-- 이 PR에서 무엇을 변경했는지 간략히 설명해주세요 -->

## 변경 유형

- [ ] feat: 신규 기능 추가
- [ ] fix: 버그 수정
- [ ] hotfix: 긴급 패치
- [ ] refactor: 리팩토링 (기능 변경 없음)
- [ ] docs: 문서 수정
- [ ] chore: 빌드/설정 변경

## 관련 이슈

Closes #<!-- Jira 또는 GitHub 이슈 번호 -->

## 변경 상세

<!-- 변경된 파일 및 내용을 설명해주세요 -->

### 수정된 환경
- [ ] dev
- [ ] staging
- [ ] prod
- [ ] 공통 모듈 (`modules/`)
- [ ] 정책 (`policies/`)
- [ ] 앱 매니페스트 (`app-manifests/`)

## SCP 보안 체크리스트

- [ ] SCP Provider v2(`samsungcloudplatformv2`) 사용
- [ ] 자격 증명 하드코딩 없음
- [ ] 허용 리전(kr-west1, kr-east1)만 사용
- [ ] 컨테이너 이미지: `registry.example.com` 전용, `latest` 태그 금지
- [ ] Pod SecurityContext 설정 (`runAsNonRoot`, `readOnlyRootFilesystem`, `allowPrivilegeEscalation: false`)
- [ ] prod 환경 critical 리소스에 `prevent_destroy = true`

## IaC 검증 결과

- [ ] `tofu validate` 통과
- [ ] `tofu plan` 결과 검토 완료 (예상치 못한 변경 없음)
- [ ] `make security-scan` 통과
- [ ] `make policy-test` 통과 (OPA/Conftest/Kyverno)

## 변경 영향도

- [ ] 기존 리소스 재생성(destroy/create) 발생 여부 확인
- [ ] 다운타임 없이 적용 가능
- [ ] 롤백 절차 확인 완료

## terraform plan 요약

```
# tofu plan 결과 핵심 내용을 여기에 붙여넣기
Plan: X to add, Y to change, Z to destroy.
```

## 스크린샷 / 참고 자료

<!-- 필요 시 첨부 -->

## 리뷰어 참고 사항

<!-- 리뷰어가 특별히 확인해야 할 부분이 있으면 기재 -->
