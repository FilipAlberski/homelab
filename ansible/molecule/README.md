# Role tests in containers

Molecule runs the roles in Rocky Linux 10 containers with systemd and
firewalld. Each scenario runs the role twice, requires `changed=0` the second
time and then tests the service from another container. Except for PostgreSQL,
it also tries to deploy a broken configuration and checks that the old one
stays in use.

It needs Docker and Internet access:

```sh
python3 -m venv .venv && source .venv/bin/activate
pip install -r ansible/molecule/requirements.txt
make deps
make molecule                 # every scenario
make molecule SCENARIO=bind   # only one
```

`base.yml` and `Dockerfile` are shared. To look around after a failure, run
these in `ansible/`:

```sh
molecule --base-config molecule/base.yml converge --scenario-name bind
docker exec -it molecule-bind bash
molecule --base-config molecule/base.yml destroy --scenario-name bind
```

Containers share the kernel of the Docker host, so these tests do not cover:

- SELinux booleans and labels,
- the PostgreSQL data disk and its mount,
- a reboot,
- the `common`, `certbot` and `grafana` roles,
- passwords copied from 1Password.
