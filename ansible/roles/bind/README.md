# bind

Serves one primary zone with IPv4 A records. Set `bind_zone`, `bind_clients`
and `bind_proxy_address` in the private inventory. Include localhost and the
controller's source network in the client list. The proxy address is shared
by the proxy and test records. Zone transfers are disabled.

Add more primary zones with `bind_extra_zones`, for example a domain for
host names. These zones also accept CNAME, SRV and TXT records, which is what
FreeIPA asks for when it uses external DNS. Every record is queried after
each run.

Add hosts that are not managed here with `bind_extra_records`. To answer the
same names inside a public domain, list it in `bind_rpz_domains`. A response
policy zone overrides only those names, so the rest of the public zone (for
example ACME TXT records) still resolves normally. Before writing it, the role
checks that each overridden name is NXDOMAIN on a public resolver. Mark a
record with `rpz: false` to keep it in the local zone only, as the `test`
record is.

The role validates the zone and configuration before reload. It records
both checksums after a successful reload so an interrupted run can retry.
The controller needs `dig` and network access to the VM on port 53.

On a host without an IPv6 default route, named runs with `-4` (`bind_ipv4_only`).
This avoided cold-cache SERVFAIL responses on the deployed IPv4-only VM.
