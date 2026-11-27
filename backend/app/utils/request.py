from __future__ import annotations

import ipaddress

from fastapi import Request

from app.config import get_settings


def _trusted_networks() -> list[ipaddress.IPv4Network | ipaddress.IPv6Network]:
    values = get_settings().trusted_proxy_cidrs
    networks = []
    for value in values.split(","):
        if not value.strip():
            continue
        try:
            networks.append(ipaddress.ip_network(value.strip(), strict=False))
        except ValueError:
            # Invalid proxy configuration never expands the trust boundary.
            continue
    return networks


def _is_trusted(address: ipaddress.IPv4Address | ipaddress.IPv6Address, networks: list) -> bool:
    return any(address.version == network.version and address in network for network in networks)


def client_ip(request: Request) -> str:
    remote = request.client.host if request.client else "127.0.0.1"
    try:
        remote_ip = ipaddress.ip_address(remote)
    except ValueError:
        return "127.0.0.1"
    if remote_ip.version == 6 and remote_ip.ipv4_mapped:
        remote_ip = remote_ip.ipv4_mapped
    networks = _trusted_networks()
    if not _is_trusted(remote_ip, networks):
        return str(remote_ip)

    forwarded = request.headers.get("x-forwarded-for", "")
    if not forwarded:
        return str(remote_ip)
    try:
        chain = [ipaddress.ip_address(part.strip()) for part in forwarded.split(",")]
    except ValueError:
        return str(remote_ip)
    # Walk from the trusted transport peer toward the client, stripping only
    # explicitly trusted proxies. Never accept a forwarded header from a peer
    # outside the configured trust boundary.
    current = remote_ip
    candidate = remote_ip
    for hop in reversed(chain):
        if not _is_trusted(current, networks):
            break
        candidate = hop.ipv4_mapped if hop.version == 6 and hop.ipv4_mapped else hop
        current = candidate
    return str(candidate)
