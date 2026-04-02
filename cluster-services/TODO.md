# Phase 1 — 클러스터 접근 후 확인 필요 항목

클러스터 프로비저닝 완료 후 아래 항목들을 실제 값으로 교체하세요.

---

## ✅ 완료 (확인 방법 포함)

| # | 파일 | 확인 명령어 | 교체 대상 |
|---|------|-------------|-----------|
| 1 | `storage/storageclasses.yaml` | `kubectl get sc bs-sc -o yaml \| grep provisioner` | `blockstorage.csi.samsungcloud.com` |
| 2 | `storage/storageclasses.yaml` | `kubectl get sc nfs-subdir-external-sc -o yaml \| grep provisioner` | `cluster.local/nfs-subdir-external-provisioner` |
| 3 | `storage/volume-snapshot-class.yaml` | `kubectl get csidriver` | `blockstorage.csi.samsungcloud.com` |
| 4 | `coredns/coredns-custom-cm.yaml` | `kubectl describe cm coredns -n kube-system \| grep -A5 "forward"` | `__SCP_DNS_SERVER_1__`, `__SCP_DNS_SERVER_2__` → 실제 SCP 내부 DNS IP로 교체 |
| 5 | `coredns/coredns-custom-cm.yaml` | SCP 콘솔 → Harbor 서버 IP 확인 | `__HARBOR_INTERNAL_IP__` → registry.example.com 실제 IP로 교체 |
| 6 | `coredns/coredns-custom-cm.yaml` | SCP 콘솔 → GitLab 서버 IP 확인 | `__GITLAB_INTERNAL_IP__` → git.example.com 실제 IP로 교체 |
| 7 | `coredns/coredns-custom-cm.yaml` | `kubectl get cm -n kube-system \| grep coredns` | ConfigMap 이름 `coredns-custom` — SKE가 자동 include 하는지 확인 |

---

## 확인 절차 (순서대로 실행)

```bash
# 1. StorageClass provisioner 이름 확인
kubectl get sc -o wide
kubectl get sc bs-sc -o yaml | grep provisioner
kubectl get sc nfs-subdir-external-sc -o yaml | grep provisioner

# 2. CSI 드라이버 이름 확인
kubectl get csidriver

# 3. CoreDNS ConfigMap 구조 확인 (custom include 방식 여부)
kubectl get cm -n kube-system | grep coredns
kubectl describe cm coredns -n kube-system

# 4. kubeconfig output 추가 가능 여부 확인
# modules/ske-cluster/outputs.tf에 아래 추가 고려:
# output "cluster_kubeconfig" {
#   value     = samsungcloudplatformv2_ske_cluster.main.kubeconfig
#   sensitive = true
# }
```

---

## 확인 완료 시 처리

각 항목 확인 후:
1. 해당 파일의 플레이스홀더 값을 실제 값으로 교체
2. 이 파일에서 해당 행을 ~~취소선~~ 처리 또는 삭제
