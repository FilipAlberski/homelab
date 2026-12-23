# kubeadm

Builds a Kubernetes cluster with one control plane and one or more workers from
the `k8s_control_plane` and `k8s_workers` groups. There is no high availability.

| Part | Choice |
|---|---|
| Kubernetes | packages from `pkgs.k8s.io` |
| Runtime | `containerd.io` from the Docker repository, because Rocky Linux 10 has none |
| Network | Calico with VXLAN and nftables, because it enforces NetworkPolicy and is tested with Kubernetes 1.37 |
| Storage | `local-path` as the default StorageClass, data stays on the node in `/var/lib/local-path-provisioner` |

Versions are pinned in `defaults/main.yml`. Both package repositories stay
disabled, so nightly updates skip Kubernetes and containerd. Update them by hand.
firewalld stays on and swap is turned off.

SELinux stays enforcing. The four control plane pods run as `spc_t`, which
SELinux does not limit, because a normal container may not read
`/etc/kubernetes`. Other pods are confined as usual.

## Settings

| Variable | Default | Purpose |
|---|---|---|
| `kubeadm_api_clients` | `[]` | Admin addresses that may use the API on port 6443 |
| `kubeadm_nodeport_clients` | hosts in `proxy` | Addresses that may use NodePorts |
| `kubeadm_pod_subnet` | `10.244.0.0/16` | Pod addresses, fixed after the first run |
| `kubeadm_service_subnet` | `10.96.0.0/16` | Service addresses, fixed after the first run |

## Firewall

| From | To | Port |
|---|---|---|
| other nodes | every node | 4789/udp (VXLAN), 10250/tcp (kubelet) |
| nodes, pods, `kubeadm_api_clients` | control plane | 6443/tcp |
| `kubeadm_nodeport_clients` | every node | NodePorts |

Calico asks to turn firewalld off, because firewalld also drops forwarded
traffic. Here the `k8s-pods` zone and the `k8s-pods-out` policy let pods out.
firewalld cannot filter NodePorts, because kube-proxy rewrites the address first.
`k8s-nodeports.service` loads a small nftables table that does it earlier.
After removing an address from `kubeadm_api_clients`, also remove its rule by
hand (`firewall-cmd --list-rich-rules`).

## kubectl on another computer

The admin kubeconfig stays on the control plane, readable only by root. It gives
full access and cannot be revoked, so keep the copy private:

```sh
(umask 077; ssh ansible@192.0.2.240 sudo cat /etc/kubernetes/admin.conf > ~/.kube/homelab.conf)
export KUBECONFIG=~/.kube/homelab.conf
kubectl get nodes
```

The computer's address must be in `kubeadm_api_clients`.

## When a run stops

The role never resets a node. It stops if a node has only part of a cluster.

- API not running: check `systemctl status kubelet`, `crictl ps -a` and
  `journalctl -u kubelet`.
- `kubeadm init` or `join` failed on a new node with nothing to keep: run
  `kubeadm reset` there, then `make site` again. On the control plane this
  **deletes the whole cluster**.
- A worker was removed with `kubectl delete node` but not rebuilt: run
  `systemctl restart kubelet` on it, and it registers again.
- A worker was rebuilt: `kubectl delete node <name>`, then `make site`.

## Upgrade

The role refuses to change the version of an installed node. Follow the
[kubeadm upgrade guide](https://kubernetes.io/docs/tasks/administer-cluster/kubeadm/kubeadm-upgrade/)
one minor version at a time, then set `kubeadm_kubernetes_version`. Packages
need `dnf --enablerepo=kubernetes`, and `kubeadm upgrade apply` needs
`--patches /etc/kubernetes/patches` to keep the SELinux setting. An upgrade also renews the certificates,
which expire after one year (`kubeadm certs check-expiration`).

## etcd snapshots

`etcd-snapshot.timer` saves etcd every night to `/var/backups/etcd` on the
control plane and keeps 7 days. **The copies are on the same host**, so they
help after a mistake, not after losing the VM. They contain all Secrets and are
not encrypted. Data in volumes is not included.

```sh
sudo systemctl start etcd-snapshot && sudo ls -l /var/backups/etcd
```

To go back to a snapshot, run this as root on the control plane. Everything
created after the snapshot is lost, and the API is down for about a minute.

```sh
ls /var/backups/etcd
snapshot=/var/backups/etcd/etcd-DATE.db

# Without their manifests the kubelet stops etcd and the API server.
mkdir -p /root/manifests && mv /etc/kubernetes/manifests/*.yaml /root/manifests/
until [ -z "$(crictl ps -q --name 'etcd|kube-apiserver')" ]; do sleep 2; done

mv /var/lib/etcd /var/lib/etcd.old
install -m 600 "$snapshot" /var/lib/restore.db
image=$(sed -n 's/^ *image: *//p' /root/manifests/etcd.yaml)
ctr -n k8s.io run --rm --mount type=bind,src=/var/lib,dst=/var/lib,options=rbind:rw \
  "$image" etcd-restore etcdutl snapshot restore /var/lib/restore.db \
  --data-dir /var/lib/etcd --bump-revision 1000000000 --mark-compacted
chmod 700 /var/lib/etcd && rm /var/lib/restore.db

mv /root/manifests/*.yaml /etc/kubernetes/manifests/
systemctl restart kubelet
kubectl --kubeconfig /etc/kubernetes/admin.conf get nodes
```

Delete `/var/lib/etcd.old` when everything works. If the restore fails, move it
back before returning the manifests.
