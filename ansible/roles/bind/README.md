# bind

Serves one primary zone with IPv4 A records. Set `bind_zone`, `bind_clients`
and `bind_proxy_address` in the private inventory. Include localhost and the
controller's source network in the client list. The proxy address is shared
by the proxy and test records. Zone transfers are disabled.

The role validates the zone and configuration before reload. It records
both checksums after a successful reload so an interrupted run can retry.
The controller needs `dig` and network access to the VM on port 53.

On a host without an IPv6 default route, named runs with `-4` (`bind_ipv4_only`).
This avoided cold-cache SERVFAIL responses on the deployed IPv4-only VM.
