"""Turn the web_services list into DNS records, NGINX sites and probes."""

from ansible.errors import AnsibleFilterError


def _checked(services):
    names = []
    for service in services:
        for key in ("name", "upstream"):
            if not service.get(key):
                raise AnsibleFilterError(f"web_services: every entry needs {key}: {service}")
        if "redirect" in service:
            raise AnsibleFilterError(f"web_services: {service['name']} cannot use redirect")
        names.append(service["name"])
    if len(names) != len(set(names)):
        raise AnsibleFilterError("web_services: names must be unique")
    return services


def web_service_records(services, proxy_address):
    """Every service name points to the proxy, not to the application host."""
    return [
        {"name": service["name"], "type": "A", "value": proxy_address}
        for service in _checked(services)
    ]


def web_service_sites(services, domain, local_zone):
    """One site per service, plus a redirect from its name in the local zone."""
    sites = []
    for service in _checked(services):
        name = f"{service['name']}.{domain}"
        site = {key: service[key] for key in service}
        site["name"] = name
        sites.append(site)
        if local_zone != domain:
            scheme = "https" if service.get("tls") else "http"
            sites.append(
                {"name": f"{service['name']}.{local_zone}", "redirect": f"{scheme}://{name}"}
            )
    return sites


def web_service_probes(services, domain, proxy_address, exporter):
    """Prometheus static_configs with one blackbox_exporter probe per service.

    The monitoring server does not use our DNS, so the probe goes to the proxy
    address and the service name is sent in the Host header and in TLS.
    """
    probes = []
    for service in _checked(services):
        name = f"{service['name']}.{domain}"
        scheme = "https" if service.get("tls") else "http"
        probes.append(
            {
                "targets": [exporter],
                "labels": {
                    "instance": name,
                    "__param_target": f"{scheme}://{proxy_address}{service.get('check_path', '/')}",
                    "__param_hostname": name,
                },
            }
        )
    return probes


class FilterModule:
    def filters(self):
        return {
            "web_service_records": web_service_records,
            "web_service_sites": web_service_sites,
            "web_service_probes": web_service_probes,
        }
