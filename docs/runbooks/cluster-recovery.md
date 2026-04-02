# 런북: 클러스터 장애 복구

---

| 항목 | 내용 |
|------|------|
| 마지막 검토일 | 2026-03-09 |
| 소요 시간 예상 | 30분 ~ 4시간 (장애 유형에 따라 다름) |
| 위험 수준 | 🔴 높음 — 서비스 전체 중단 가능 |
| 담당 역할 | Platform Engineer / SRE (SCP 지원팀 협력 필요 가능) |

---

## 사전 확인 체크리스트

절차 시작 전 아래 항목을 모두 확인하십시오.

- [ ] kubectl 접속 가능 여부 확인
  ```bash
  kubectl cluster-info
  ```
- [ ] 현재 클러스터 전반 상태 스냅샷 저장
  ```bash
  SNAPSHOT_DIR="/tmp/cluster-snapshot-$(date +%Y%m%d%H%M%S)"
  mkdir -p $SNAPSHOT_DIR
  kubectl get nodes -o wide > $SNAPSHOT_DIR/nodes.txt
  kubectl get pods -A --field-selector=status.phase!=Running > $SNAPSHOT_DIR/non-running-pods.txt
  kubectl get events --sort-by='.lastTimestamp' -A | tail -100 > $SNAPSHOT_DIR/events.txt
  echo "스냅샷 저장 완료: $SNAPSHOT_DIR"
  ```
- [ ] SCP 콘솔에서 SKE 클러스터 상태 확인 (https://console.scp.samsungsds.com)
- [ ] 장애 범위 파악 (노드 장애 / 컨트롤 플레인 장애 / 네트워크 장애 / 스토리지 장애)
- [ ] 장애 발생 시각 및 최근 변경 이력 확인
  ```bash
  # 최근 ArgoCD 동기화 이력
  argocd app history app-of-apps 2>/dev/null | tail -10
  ```
- [ ] 스테이징/프로덕션 환경 여부 확인 — prod 작업 시 변경 관리 승인 필요

---

## 1. 증상 확인

```bash
# 노드 상태 확인
kubectl get nodes -o wide

# 시스템 Pod 상태 확인
kubectl get pods -n kube-system
kubectl get pods -n argocd
kubectl get pods -n istio-system

# 이벤트 확인
kubectl get events --sort-by='.lastTimestamp' -A | tail -50
```

### 장애 유형별 빠른 진단

```bash
# 노드별 리소스 사용량 확인
kubectl top nodes 2>/dev/null || echo "metrics-server 미응답"

# Pending 상태 Pod 원인 확인
kubectl get pods -A --field-selector=status.phase=Pending -o wide

# CrashLoopBackOff Pod 확인
kubectl get pods -A | grep CrashLoopBackOff

# 네트워크 정책 문제 확인 (Istio)
kubectl get pods -n istio-system
istioctl proxy-status 2>/dev/null | grep -v SYNCED | head -20
```

---

## 2. 노드 장애 시 대응

**위험 수준**: 🟡 중간 — 해당 노드의 워크로드 임시 중단

```bash
# 장애 노드 cordon (신규 Pod 스케줄링 중단)
kubectl cordon <node-name>

# 기존 Pod 다른 노드로 이동
kubectl drain <node-name> --ignore-daemonsets --delete-emptydir-data

# SCP 콘솔에서 노드 재시작 또는 교체 후 uncordon
kubectl uncordon <node-name>
```

### 노드 상태별 추가 대응

```bash
# NotReady 노드 상세 확인
kubectl describe node <node-name> | grep -A 20 "Conditions:"

# 노드 kubelet 로그 확인 (SCP 콘솔 또는 SSH)
journalctl -u kubelet -n 100 --no-pager

# 노드가 클러스터에서 완전히 분리된 경우 강제 삭제 (데이터 손실 주의)
# kubectl delete node <node-name>
```

### 롤백 절차

drain 후 문제 발생 시 (노드 복구 완료 이후):

```bash
# 노드를 스케줄 가능 상태로 복원
kubectl uncordon <node-name>

# drain된 Pod들의 재스케줄링 확인
kubectl get pods -A -o wide | grep <node-name>
```

### 완료 검증

```bash
# 노드 Ready 상태 확인
kubectl get nodes | grep <node-name>

# 해당 노드에 Pod가 정상 스케줄되는지 확인
kubectl get pods -A -o wide | grep <node-name> | head -10

# 전체 클러스터 워크로드 정상 여부 확인
kubectl get pods -A | grep -v Running | grep -v Completed
```

---

## 3. etcd 백업 복구 (SKE 관리형 — SCP 지원팀 연락)

SKE는 관리형 쿠버네티스로 etcd 직접 접근 불가.
장애 시 SCP 지원팀(support@samsungsds.com)에 문의.

### SCP 지원팀 연락 시 제공할 정보

```bash
# 클러스터 ID 확인 (SCP 콘솔에서도 확인 가능)
kubectl get nodes -o jsonpath='{.items[0].metadata.labels.alpha\.kubernetes\.io/cluster-name}' 2>/dev/null

# 장애 시점 이벤트 수집
kubectl get events --sort-by='.lastTimestamp' -A > /tmp/events-for-support.txt

# 노드 상태 수집
kubectl get nodes -o yaml > /tmp/nodes-for-support.yaml

echo "지원팀 제공 파일:"
ls -la /tmp/*-for-support*
```

### etcd 문제 의심 증상

- API 서버 응답 지연 (수 초 이상)
- `kubectl` 명령이 timeout 발생
- Pod 생성/삭제가 처리되지 않음
- 이벤트에서 `etcdserver: request timed out` 확인

---

## 4. 컨트롤 플레인 장애 시 대응

SKE 관리형 환경에서는 컨트롤 플레인(API Server, Scheduler, Controller Manager)이 SCP 관리 영역에 있으므로 SCP 지원팀을 통해 처리합니다.

### 사용자 영역에서 확인 가능한 항목

```bash
# API 서버 응답 확인
kubectl get --raw /healthz

# 컨트롤러 상태 확인
kubectl get componentstatuses 2>/dev/null

# API 서버 인증서 만료 확인
kubectl get csr -A
```

---

## 5. 애플리케이션 레이어 복구

### Namespace 단위 복구

```bash
# 특정 Namespace의 모든 Deployment 재시작
kubectl rollout restart deployment -n <namespace>

# StatefulSet 재시작
kubectl rollout restart statefulset -n <namespace>

# 재시작 진행 상황 확인
kubectl rollout status deployment -n <namespace> --timeout=300s
```

### ArgoCD 복구

ArgoCD 장애 시 `docs/runbooks/argocd-disaster-recovery.md` 참조.

```bash
# ArgoCD Application 강제 동기화 (재배포 불포함)
argocd app sync <app-name> --force

# 모든 Application 동기화 상태 확인
argocd app list | awk '{print $1, $2, $7}' | column -t
```

### 롤백 절차 (애플리케이션 레이어)

```bash
# Deployment 직전 버전으로 롤백
kubectl rollout undo deployment/<deployment-name> -n <namespace>

# 특정 리비전으로 롤백
kubectl rollout undo deployment/<deployment-name> -n <namespace> --to-revision=<N>

# ArgoCD를 통한 이전 커밋으로 롤백
argocd app rollback <app-name> <revision-id>
```

### 완료 검증

```bash
# 전체 클러스터 Pod 상태 요약
kubectl get pods -A | awk '{print $4}' | sort | uniq -c | sort -rn

# 주요 서비스 엔드포인트 응답 확인
for svc in service.example.internal service.example.internal; do
  echo -n "$svc: "
  curl -s -o /dev/null -w "%{http_code}" https://$svc/healthz 2>/dev/null || echo "연결 실패"
done

# 노드 전체 Ready 확인
kubectl get nodes | grep -v Ready | grep -v NAME
```

---

## 비상 연락처

| 역할 | 연락처 |
|------|--------|
| SCP 지원팀 (etcd/컨트롤 플레인) | support@samsungsds.com |
| Platform팀 온콜 | 내부 PagerDuty/슬랙 `#sre-oncall` |
| SCP 콘솔 | https://console.scp.samsungsds.com |
