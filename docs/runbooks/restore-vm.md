# Restore a VM

This tests a VM backup without touching the original. The copy keeps the static
IP and MAC address of the original, so its network link stays down the whole
time. Do not connect it. `tests/restore-vm.sh` does the risky steps:

- It accepts only VMIDs 900 to 999, and only when the ID is free in the cluster.
- It stops if the storage lacks space for the full disks and a 20% margin.
- It starts the copy only after every network link is down.
- Without `--run` it only checks and prints.

## Restore

1. Copy the script to the Proxmox host and log in there as root.

   ```sh
   scp tests/restore-vm.sh root@<proxmox>:
   ```

2. Find the backup, the target storage and enough free memory for a second VM.

   ```sh
   pvesm list <backup-storage> --content backup --vmid <vmid>
   pvesm status --content images
   free -h
   ```

3. Do a dry run, read the summary, then repeat it with `--run`. The restore
   loads the disks, so avoid busy hours and the backup window.

   ```sh
   ./restore-vm.sh restore <backup-storage>:backup/<file>.vma.zst 950 <storage>
   ./restore-vm.sh --run restore <backup-storage>:backup/<file>.vma.zst 950 <storage>
   ```

The script prints the time of the restore and the time until the guest agent
answers. The copy has the tag `restore-test` and does not start with the host.
Its name stays the same, because a new name makes cloud-init run again.

## Check

`qm guest cmd 950 get-fsinfo` lists the mounted disks. Rocky Linux blocks
`qm guest exec`, so do the rest in the console of VM 950 in Proxmox. Log in as
`ansible` with the password from the time of the backup.

```sh
systemctl --failed        # units that wait for the network may be listed
findmnt --real
sudo journalctl -b -p err
```

| VM | Check in the console |
|---|---|
| DNS | `dig @127.0.0.1 <local-name>` returns the proxy address |
| Proxy | `sudo nginx -t`, then `curl -H 'Host: <test-name>' http://127.0.0.1/` |
| Monitoring | `curl http://127.0.0.1:9090/-/ready` |
| Database | `sudo -iu postgres psql -l`, then row counts as in [restore-postgresql.md](restore-postgresql.md) |

Write down the date of the backup, both times and what failed.

## Clean up

```sh
./restore-vm.sh destroy 950
./restore-vm.sh --run destroy 950
```

It refuses a VM without the `restore-test` tag. If a restore broke before the
tag was set, compare `qm config 950` with the original before `qm destroy 950`.

## Replace a lost VM

This is not a test: the VM needs its own VMID and network. Make sure that the
old VM is stopped or gone, restore with
`qmrestore <archive> <vmid> --storage <storage>` and start it. Then run
`make plan` and review any difference before applying anything.
