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
        if not isinstance(service.get("alert", True), bool):
            raise AnsibleFilterError(f"web_services: {service['name']}: alert must be true or false")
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
        site = {key: service[key] for key in service if key != "alert"}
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
    The alert rules skip probes with the label alert="false".
    """
    probes = []
    for service in _checked(services):
        name = f"{service['name']}.{domain}"
        scheme = "https" if service.get("tls") else "http"
        labels = {
            "instance": name,
            "__param_target": f"{scheme}://{proxy_address}{service.get('check_path', '/')}",
            "__param_hostname": name,
        }
        if not service.get("alert", True):
            labels["alert"] = "false"
        probes.append({"targets": [exporter], "labels": labels})
    return probes


def external_site_probes(sites, exporter):
    """Prometheus static_configs for sites that are not behind this proxy.

    They are probed like a visitor sees them: public DNS name over HTTPS.
    """
    probes = []
    for site in sites:
        name = str(site.get("name") or "")
        path = site.get("check_path", "/")
        if "." not in name or "/" in name or not path.startswith("/"):
            raise AnsibleFilterError(
                f"blackbox_external_sites: use a name like shop.example.com "
                f"and a check_path that starts with /: {site}"
            )
        probes.append(
            {
                "targets": [exporter],
                "labels": {
                    "instance": name,
                    "site": "external",
                    "__param_module": "external",
                    "__param_target": f"https://{name}{path}",
                },
            }
        )
    names = [probe["labels"]["instance"] for probe in probes]
    if len(names) != len(set(names)):
        raise AnsibleFilterError("blackbox_external_sites: names must be unique")
    return probes


class FilterModule:
    def filters(self):
        return {
            "web_service_records": web_service_records,
            "web_service_sites": web_service_sites,
            "web_service_probes": web_service_probes,
            "external_site_probes": external_site_probes,
        }
