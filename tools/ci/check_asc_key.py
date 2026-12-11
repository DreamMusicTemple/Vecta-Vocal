#!/usr/bin/env python3
"""Checks the App Store Connect API key secrets before the archive, and says
which one is wrong without printing any secret value."""
import json, os, re, sys, time, urllib.request, urllib.error

def err(msg): print(f"::error::{msg}"); return False

kid = os.environ.get("ASC_KEY_ID", "").strip()
iss = os.environ.get("ASC_ISSUER_ID", "").strip()
pem = os.environ.get("ASC_PRIVATE_KEY", "")
team = os.environ.get("APPLE_TEAM_ID", "").strip()
ok = True
if not re.fullmatch(r"[A-Z0-9]{10}", kid):
    ok = err(f"VEKTUR_VOCAL_ASC_KEY_ID should be 10 capital letters/digits (it has {len(kid)} characters). Use the Key ID column in App Store Connect → Integrations.")
if not re.fullmatch(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}", iss.lower()):
    ok = err(f"VEKTUR_VOCAL_ASC_ISSUER_ID should be a UUID like 69a6de7f-…-… (it has {len(iss)} characters). It is shown above the keys list in App Store Connect → Integrations.")
if "BEGIN PRIVATE KEY" not in pem or "END PRIVATE KEY" not in pem:
    ok = err("VEKTUR_VOCAL_ASC_PRIVATE_KEY must be the whole .p8 text, including the -----BEGIN PRIVATE KEY----- and -----END PRIVATE KEY----- lines.")
if not re.fullmatch(r"[A-Z0-9]{10}", team):
    ok = err(f"VEKTUR_VOCAL_APPLE_TEAM_ID should be 10 capital letters/digits (it has {len(team)} characters). See developer.apple.com → Account → Membership details.")
if not ok: sys.exit(1)

try:
    import jwt
    token = jwt.encode({"iss": iss, "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
                       pem.replace("\\n", "\n"), algorithm="ES256", headers={"kid": kid, "typ": "JWT"})
except Exception as e:
    err(f"VEKTUR_VOCAL_ASC_PRIVATE_KEY could not be read as a .p8 key ({type(e).__name__}). Paste the file's text again, unchanged.")
    sys.exit(1)

req = urllib.request.Request("https://api.appstoreconnect.apple.com/v1/apps?limit=200&fields[apps]=bundleId,name",
                             headers={"Authorization": f"Bearer {token}"})
try:
    apps = json.load(urllib.request.urlopen(req, timeout=30))["data"]
except urllib.error.HTTPError as e:
    if e.code == 401:
        err("Apple rejected the key (401). The Key ID, the .p8 text and the Issuer ID do not belong together, or the key is revoked. "
            "Make sure VEKTUR_VOCAL_ASC_KEY_ID is the Key ID of the same (active) key whose .p8 is in VEKTUR_VOCAL_ASC_PRIVATE_KEY.")
    elif e.code == 403:
        err("Apple accepted the key but it lacks access (403). Give it the Admin role.")
    else:
        err(f"App Store Connect answered {e.code}.")
    sys.exit(1)

print("✓ Apple accepted the API key.")
ids = {a["attributes"]["bundleId"]: a["attributes"]["name"] for a in apps}
want = "com.dreammusictemple.vekturvocal"
if want in ids:
    print(f"✓ App record found: {ids[want]} ({want})")
else:
    print(f"::warning::No App Store Connect app record uses {want} yet. Create it (Apps → + → New App) or the upload will be refused.")
