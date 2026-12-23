# Runbooks

| Runbook | Purpose | Used for real |
|---|---|---|
| [provision-vm.md](provision-vm.md) | Create a new VM and apply the baseline | Yes, for all five VMs |
| [restore-postgresql.md](restore-postgresql.md) | Test a database dump or rebuild the server | Dump test only, with made-up data |
| [restore-vm.md](restore-vm.md) | Test a VM backup on an isolated copy | Not yet, the script is tested with fake commands |
| [incident-drill.md](incident-drill.md) | Break a test service and find the cause | Not yet |

If a service stops working, start with the table
[Find the layer](incident-drill.md#find-the-layer).
