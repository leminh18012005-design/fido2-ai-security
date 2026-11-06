import json
import secrets
import sys
from pathlib import Path

from webauthn import generate_registration_options, options_to_json
from webauthn.helpers.cose import COSEAlgorithmIdentifier

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))


def test_registration_options_match_browser_contract() -> None:
    options = json.loads(
        options_to_json(
            generate_registration_options(
                rp_id="localhost",
                rp_name="FIDO2 AI Security System",
                user_name="demo",
                user_display_name="Demo User",
                user_id=secrets.token_bytes(32),
                challenge=secrets.token_bytes(32),
                supported_pub_key_algs=[COSEAlgorithmIdentifier.ECDSA_SHA_256],
            )
        )
    )
    assert len(options["challenge"]) > 32
    assert options["rp"] == {"name": "FIDO2 AI Security System", "id": "localhost"}
    assert options["user"]["name"] == "demo"
    assert options["user"]["displayName"] == "Demo User"
    assert options["pubKeyCredParams"] == [{"type": "public-key", "alg": -7}]


def test_registration_options_allow_compatible_authenticators(monkeypatch) -> None:
    from types import SimpleNamespace
    from uuid import uuid4

    monkeypatch.setenv("DATABASE_URL", "sqlite+pysqlite:///:memory:")
    monkeypatch.setenv("SESSION_SECRET", "test-session-secret")
    import app.routers.auth as auth
    from webauthn.helpers.structs import PublicKeyCredentialHint, UserVerificationRequirement

    captured: dict[str, object] = {}

    def fake_generate_registration_options(**kwargs):
        captured.update(kwargs)
        return object()

    class FakeResult:
        def all(self):
            return []

    class FakeDatabase:
        def scalars(self, _query):
            return FakeResult()

        def add(self, _record):
            pass

        def commit(self):
            pass

    monkeypatch.setattr(auth, "generate_registration_options", fake_generate_registration_options)
    monkeypatch.setattr(auth, "options_to_json", lambda _options: '{"challenge":"test"}')
    monkeypatch.setattr(
        auth,
        "get_settings",
        lambda: SimpleNamespace(rp_id="localhost", rp_name="FIDO2 AI Security System"),
    )

    result = auth._create_registration_options(
        SimpleNamespace(
            id=uuid4(),
            webauthn_user_id=b"user-id",
            username="demo",
            display_name="Demo User",
        ),
        SimpleNamespace(client=SimpleNamespace(host="127.0.0.1")),
        FakeDatabase(),
    )

    selection = captured["authenticator_selection"]
    assert selection.authenticator_attachment is None
    assert selection.user_verification == UserVerificationRequirement.REQUIRED
    assert captured["hints"] == [
        PublicKeyCredentialHint.CLIENT_DEVICE,
        PublicKeyCredentialHint.SECURITY_KEY,
        PublicKeyCredentialHint.HYBRID,
    ]
    assert result == {"challenge": "test"}
