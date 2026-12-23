# grafana_repo

Adds the Grafana RPM repository for the `loki` and `alloy` roles. Rocky Linux
and EPEL 10 do not have these packages. The repository is disabled and limited
to `loki` and `alloy`, because it also has its own `grafana` package.

`dnf update` and dnf-automatic skip a disabled repository. Update by changing
`loki_version` or `alloy_version`, then check the release notes first.
