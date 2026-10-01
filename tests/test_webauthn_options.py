import json
import secrets

from webauthn import generate_registration_options, options_to_json
from webauthn.helpers.cose import COSEAlgorithmIdentifier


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
