"""Manual Gemini consistency evaluation; default mode uses a deterministic mock."""
from __future__ import annotations

import argparse
import json
import os
import sys
import time
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))
from app.services.gemini_risk_assessor import _call_gemini, _validate
from app.services.risk_features import FEATURE_NAMES

SCENARIOS = {
    "normal": {"is_new_device": False, "is_new_ip": False, "is_bot_ua": False, "failed_attempts_10m": 0},
    "legitimate_device_change": {"is_new_device": True, "is_new_ip": True, "is_bot_ua": False, "failed_attempts_10m": 0},
    "bot": {"is_new_device": True, "is_new_ip": True, "is_bot_ua": True, "failed_attempts_10m": 0},
    "credential_stuffing": {"is_new_device": True, "is_new_ip": True, "is_bot_ua": True, "accounts_per_ip": 5},
    "password_brute_force": {"is_new_device": False, "is_new_ip": False, "failed_attempts_10m": 6},
}


def mock_assess(features):
    if features.get("is_bot_ua") is True or (features.get("accounts_per_ip") or 0) >= 3 or (features.get("failed_attempts_10m") or 0) >= 3:
        score, decision = 68, "STEP_UP"
    elif features.get("is_new_device") is True or features.get("is_new_ip") is True:
        score, decision = 35, "STEP_UP"
    else:
        score, decision = 8, "ALLOW"
    reasons = []
    for name in FEATURE_NAMES:
        val=features.get(name)
        if val is True or (isinstance(val, (int,float)) and not isinstance(val,bool) and val > 0):
            reasons.append({"signal":name,"effect":"increases_risk","explanation":"Mock evaluation of this supplied signal."})
    return {"risk_score":score,"decision":decision,"confidence":0.8,"reasons":reasons[:10],"missing_data":[name for name,val in features.items() if val is None]}


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--live", action="store_true", help="Call Gemini; requires explicit environment gate and quota cap")
    parser.add_argument("--live-max-calls", type=int, default=0)
    args=parser.parse_args()
    if args.live:
        if os.getenv("FIDOGUARD_EVAL_LIVE") != "true":
            parser.error("Set FIDOGUARD_EVAL_LIVE=true to authorize live Gemini calls")
        if args.live_max_calls < 50 or args.live_max_calls > 50:
            parser.error("--live-max-calls must be explicitly set to 50 (5 scenarios × 10 attempts)")
        if not os.getenv("GEMINI_API_KEY"):
            parser.error("GEMINI_API_KEY is required for --live")
    tally={}
    for scenario, values in SCENARIOS.items():
        snapshot={name:None for name in FEATURE_NAMES}; snapshot.update(values)
        decisions=[]
        for attempt in range(10):
            result=_validate(_call_gemini(snapshot, "vi"),snapshot) if args.live else mock_assess(snapshot)
            decisions.append(result["decision"])
            if args.live and (scenario,attempt)!=(list(SCENARIOS)[-1],9):
                time.sleep(2.0)  # <= 0.5 requests/second; explicit hard cap: 50 calls.
        counts=Counter(decisions)
        tally[scenario]={"attempts":len(decisions),"consistent_rate":max(counts.values())/len(decisions),"decisions":dict(counts)}
    print(json.dumps({"synthetic_only":True,"live":args.live,"interpretation":"Consistency only; not evidence of real attack detection.","scenarios":tally},ensure_ascii=False,indent=2))

if __name__ == "__main__": main()
