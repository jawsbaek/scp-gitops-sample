# 런북: ArgoCD 재해 복구

---

| 항목 | 내용 |
|------|------|
| 마지막 검토일 | 2026-03-09 |
| 소요 시간 예상 | 30분 ~ 2시간 (장애 범위에 따라 다름) |
| 위험 수준 | 🔴 높음 — 전체 GitOps 동기화 중단 가능 |
| 담당 역할 | Platform Engineer / SRE |

---

## 사전 확인 체크리스트

절차 시작 전 아래 항목을 모두 확인하십시오.

- [ ] kubectl 컨텍스트가 올바른 클러스터를 가리키는지 확인
  ```bash
  kubectl config current-context
  ```
- [ ] ArgoCD CLI 버전 확인 (서버 버전과 일치 여부)
  ```bash
  argocd version --client
  ```
- [ ] GitLab 저장소 접근 가능 여부 확인
  ```bash
  curl -s -o /dev/null -w "%{http_code}" https://git.example.com/platform/scp-gitops-gemini.git
  ```
- [ ] `GITLAB_USER`, `GITLAB_TOKEN` 환경변수 설정 여부 확인
  ```bash
  echo "GITLAB_USER=${GITLAB_USER}" && echo "GITLAB_TOKEN 길이: ${#GITLAB_TOKEN}"
  ```
- [ ] 현재 ArgoCD Application 동기화 상태 스냅샷 저장 (복구 기준점)
  ```bash
  kubectl get applications -n argocd -o json > /tmp/argocd-apps-snapshot-$(date +%Y%m%d%H%M%S).json
  ```
- [ ] 영향받는 네임스페이스 및 Application 목록 파악
  ```bash
  argocd app list 2>/dev/null || kubectl get applications -n argocd
  ```

---

## ArgoCD Pod 재시작

**위험 수준**: 🟡 중간 — 재시작 중 신규 동기화 요청 처리 불가

```bash
# ArgoCD 구성요소 재시작
kubectl rollout restart deployment -n argocd

# 상태 확인 (모든 Pod가 Running이 될 때까지 대기)
kubectl get pods -n argocd -w
```

### 롤백 절차

Pod 재시작 후 이전 버전으로 되돌려야 하는 경우:

```bash
# 직전 ReplicaSet으로 롤백
kubectl rollout undo deployment/argocd-server -n argocd
kubectl rollout undo deployment/argocd-application-controller -n argocd
kubectl rollout undo deployment/argocd-repo-server -n argocd

# 롤백 상태 확인
kubectl rollout status deployment/argocd-server -n argocd
```

### 완료 검증

```bash
# 모든 ArgoCD Pod가 Running 상태인지 확인
kubectl get pods -n argocd

# ArgoCD API 서버 응답 확인
kubectl exec -n argocd deploy/argocd-server -- argocd version --server-addr localhost:8080 --plaintext

# Application 동기화 상태 복구 확인
kubectl get applications -n argocd -o wide
```

---

## App-of-Apps 재부트스트랩

**위험 수준**: 🔴 높음 — 전체 Application 재배포 유발 가능

ArgoCD 완전 재설치 필요 시:

### 사전 작업: 현재 상태 백업

```bash
# 모든 Application 정의 백업
kubectl get applications -n argocd -o yaml > /tmp/argocd-applications-backup-$(date +%Y%m%d%H%M%S).yaml

# AppProject 백업
kubectl get appproject -n argocd -o yaml > /tmp/argocd-appprojects-backup-$(date +%Y%m%d%H%M%S).yaml
```

### 재설치 절차

```bash
# 1. ArgoCD 재설치
/usr/bin/make argocd-install ENV=<env>

# 2. GitLab 저장소 Secret 재생성 (아래 섹션 참조)

# 3. App-of-Apps 루트 Application 재적용
kubectl apply -f gitops-control-plane/apps/app-of-apps.yaml

# 4. 전체 Sync 트리거
argocd app sync app-of-apps --cascade
```

### 롤백 절차

재설치 후 문제 발생 시 백업에서 복구:

```bash
# 백업된 Application 정의 복원
kubectl apply -f /tmp/argocd-applications-backup-<timestamp>.yaml

# AppProject 복원
kubectl apply -f /tmp/argocd-appprojects-backup-<timestamp>.yaml
```

### 완료 검증

```bash
# App-of-Apps가 Synced/Healthy 상태인지 확인
argocd app get app-of-apps

# 하위 Application들이 모두 동기화되었는지 확인
argocd app list | grep -v Synced

# 특정 환경 Application 상태 확인
argocd app list --project <env>-project
```

---

## GitLab 저장소 Secret 재생성

**위험 수준**: 🟡 중간 — 기존 Secret 덮어쓰기

```bash
kubectl -n argocd create secret generic argocd-repo-gitlab \
  --from-literal=type=git \
  --from-literal=url="https://git.example.com/platform/scp-gitops-gemini.git" \
  --from-literal=username="${GITLAB_USER}" \
  --from-literal=password="${GITLAB_TOKEN}" \
  --dry-run=client -o yaml | kubectl apply -f -
```

### 롤백 절차

```bash
# Secret이 잘못 생성된 경우 삭제 후 재생성
kubectl delete secret argocd-repo-gitlab -n argocd

# 정확한 자격증명으로 재생성 (위 명령 재실행)
```

### 완료 검증

```bash
# Secret 생성 확인 (값은 노출되지 않음)
kubectl get secret argocd-repo-gitlab -n argocd -o jsonpath='{.data.url}' | base64 -d

# ArgoCD에서 저장소 연결 상태 확인
argocd repo list

# 저장소 연결 테스트
argocd repo get https://git.example.com/platform/scp-gitops-gemini.git
```

---

## 비상 연락처

| 역할 | 연락처 |
|------|--------|
| SCP 지원팀 | support@samsungsds.com |
| Platform팀 온콜 | 내부 PagerDuty/슬랙 `#sre-oncall` |
