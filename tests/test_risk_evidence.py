from pathlib import Path
import sys
from types import SimpleNamespace
import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

from starlette.requests import Request

import app.utils.request as request_utils
import app.services.risk_evidence as risk_evidence
from app.services.risk_evidence import HttpNetworkIntelProvider, MaxMindGeoIPProvider


@pytest.fixture(autouse=True)
def clear_network_provider_cache():
    with risk_evidence._network_cache_lock:
        risk_evidence._network_cache.clear()


def make_request(remote, headers=None):
    raw_headers = [(key.lower().encode(), value.encode()) for key, value in (headers or {}).items()]
    return Request({
        "type": "http", "asgi": {"version": "3.0"}, "http_version": "1.1",
        "method": "GET", "scheme": "http", "path": "/", "raw_path": b"/",
        "query_string": b"", "headers": raw_headers, "server": ("test", 80),
        "client": (remote, 1234),
    })


def test_forwarded_ip_is_ignored_when_transport_peer_is_untrusted(monkeypatch):
    monkeypatch.setattr(request_utils, "get_settings", lambda: SimpleNamespace(trusted_proxy_cidrs="10.0.0.0/8"))
    request = make_request("198.51.100.2", {"x-forwarded-for": "203.0.113.8"})
    assert request_utils.client_ip(request) == "198.51.100.2"


def test_forwarded_ip_is_used_only_behind_configured_proxy(monkeypatch):
    monkeypatch.setattr(request_utils, "get_settings", lambda: SimpleNamespace(trusted_proxy_cidrs="10.0.0.0/8"))
    request = make_request("10.0.0.2", {"x-forwarded-for": "203.0.113.8, 10.0.0.3"})
    assert request_utils.client_ip(request) == "203.0.113.8"


def test_ipv4_mapped_ipv6_is_normalized(monkeypatch):
    monkeypatch.setattr(request_utils, "get_settings", lambda: SimpleNamespace(trusted_proxy_cidrs=""))
    request = make_request("::ffff:192.0.2.8")
    assert request_utils.client_ip(request) == "192.0.2.8"


def test_geoip_missing_database_is_unavailable():
    assert MaxMindGeoIPProvider(None).lookup("8.8.8.8").status == "UNAVAILABLE"
    assert MaxMindGeoIPProvider("unused.mmdb").lookup("127.0.0.1").reason == "NON_PUBLIC_IP"


def test_network_intel_missing_config_and_private_ip_are_unavailable():
    assert HttpNetworkIntelProvider(None, None).lookup("8.8.8.8").status == "UNAVAILABLE"
    assert HttpNetworkIntelProvider("https://example.invalid", "secret").lookup("127.0.0.1").status == "UNAVAILABLE"


def test_network_provider_parses_bounded_valid_response(monkeypatch):
    seen = {}

    class Response:
        status = 200
        def __enter__(self): return self
        def __exit__(self, *_args): return None
        def read(self, _limit): return b'{"vpn_or_proxy":true,"asn":64512,"reputation":"bad","threat_confirmed":true,"confidence":0.92}'

    def fake_urlopen(request, timeout):
        seen["body"] = request.data
        seen["authorization"] = request.get_header("Authorization")
        seen["timeout"] = timeout
        return Response()

    monkeypatch.setattr(risk_evidence, "urlopen", fake_urlopen)
    result = HttpNetworkIntelProvider("https://intel.example/check", "server-secret", 1.5).lookup("8.8.8.8")
    assert result.status == "AVAILABLE"
    assert result.vpn_or_proxy is True
    assert result.threat_confirmed is True
    assert result.confidence == 0.92
    assert seen["authorization"] == "Bearer server-secret"
    assert b"8.8.8.8" in seen["body"]
    assert seen["timeout"] == 1.5


def test_network_provider_rejects_malformed_response(monkeypatch):
    class Response:
        status = 200
        def __enter__(self): return self
        def __exit__(self, *_args): return None
        def read(self, _limit): return b'{"confidence":4}'

    monkeypatch.setattr(risk_evidence, "urlopen", lambda *_args, **_kwargs: Response())
    result = HttpNetworkIntelProvider("https://intel.example/check", "server-secret").lookup("8.8.4.4")
    assert result.status == "ERROR"
    assert result.reason == "PROVIDER_RESPONSE_INVALID"


def test_network_provider_retries_once_and_caches_success(monkeypatch):
    calls = 0
    class Response:
        status = 200
        def __enter__(self): return self
        def __exit__(self, *_args): return None
        def read(self, _limit): return b'{"vpn_or_proxy":false,"confidence":0.9}'
    def fake_urlopen(*_args, **_kwargs):
        nonlocal calls
        calls += 1
        if calls == 1:
            raise risk_evidence.URLError("temporary")
        return Response()
    monkeypatch.setattr(risk_evidence, "urlopen", fake_urlopen)
    provider = HttpNetworkIntelProvider("https://intel.example/check", "server-secret")
    assert provider.lookup("8.8.8.8").status == "AVAILABLE"
    assert provider.lookup("8.8.8.8").status == "AVAILABLE"
    assert calls == 2


def test_network_provider_rejects_non_https_and_private_endpoints(monkeypatch):
    result = HttpNetworkIntelProvider("http://127.0.0.1/internal", "server-secret").lookup("8.8.8.8")
    assert result.status == "ERROR"
    assert result.reason == "PROVIDER_URL_REJECTED"
