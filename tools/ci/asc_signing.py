#!/usr/bin/env python3
"""Signing for the TestFlight workflow through the App Store Connect API,
without Xcode's cloud signing (xcodebuild's own sign-in with an API key is
unreliable on CI; Apple DTS suggests fetching the profiles with the API and
signing manually).

  asc_signing.py prepare <workdir>   ephemeral Apple Distribution certificate
                                     (CSR made on the runner), installed in a
                                     temporary keychain; App Store profile for
                                     the app; writes $GITHUB_ENV values and
                                     ExportOptions.plist.
  asc_signing.py cleanup <workdir>   deletes the profiles and revokes the
                                     certificate. Builds already uploaded are not
                                     affected: Apple re-signs TestFlight and App
                                     Store builds with its own certificate.

Environment: ASC_KEY_ID, ASC_ISSUER_ID, KEY_PATH (the .p8), APPLE_TEAM_ID,
GITHUB_RUN_NUMBER, GITHUB_ENV. Never prints a secret.
"""
import base64, json, os, plistlib, subprocess, sys, time, urllib.error, urllib.request
import jwt

API = "https://api.appstoreconnect.apple.com/v1"
# Names unique to Vektur Vocal — see docs/SIGNING_NAMES.md before changing.
APP_ID = "com.dreammusictemple.vekturvocal"
APP_NAME = "Vektur Vocal"
CI_NAME = "Vektur Vocal CI"          # certificate CN and profile-name prefix


def fail(msg):
    print(f"::error::{msg}")
    sys.exit(1)


def token():
    with open(os.environ["KEY_PATH"]) as f:
        key = f.read()
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
                      key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


CERT_LIMIT_HINT = ("If Apple says the maximum number of certificates has been reached: another app's "
                   "TestFlight run may be signing at the same moment, or an earlier run was cancelled before "
                   "its clean-up. In developer.apple.com → Certificates, revoke the leftover Distribution "
                   "certificates named '<app> CI <number>' (each app's CI uses its own name) and run again.")


def call(method, path, body=None, ok_missing=False, on_error=""):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            data = r.read()
            return json.loads(data) if data else {}
    except urllib.error.HTTPError as e:
        if ok_missing and e.code == 404:
            return None
        detail = e.read().decode(errors="replace")
        try:
            errs = json.loads(detail).get("errors", [])
            detail = " · ".join(f"{x.get('title', '')}: {x.get('detail', '')}" for x in errs) or detail
        except ValueError:
            pass
        fail(f"App Store Connect {method} {path.split('?')[0]} → {e.code}. {detail} {on_error}".strip())


def run(*cmd, quiet=False):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        fail(f"{cmd[0]} {cmd[1] if len(cmd) > 1 else ''} failed: {(r.stderr or r.stdout).strip()[:400]}")
    return r.stdout


def bundle_id(identifier, name):
    found = [b for b in call("GET", f"/bundleIds?filter[identifier]={identifier}&limit=200")["data"]
             if b["attributes"]["identifier"] == identifier]
    if found:
        return found[0]["id"], False
    print(f"Registering the App ID {identifier}")
    b = call("POST", "/bundleIds", {"data": {"type": "bundleIds", "attributes": {
        "identifier": identifier, "name": name, "platform": "IOS"}}})["data"]
    return b["id"], True


def prepare(work):
    os.makedirs(work, exist_ok=True)
    state = {"profiles": [], "certificate": None}
    save = lambda: json.dump(state, open(f"{work}/state.json", "w"))
    save()
    runno = os.environ.get("GITHUB_RUN_NUMBER", "0")

    app_bid, _ = bundle_id(APP_ID, APP_NAME)

    # Certificate from a CSR made here; the private key never leaves the runner.
    run("openssl", "req", "-new", "-newkey", "rsa:2048", "-nodes", "-keyout", f"{work}/dist.key",
        "-out", f"{work}/dist.csr", "-subj", f"/CN={CI_NAME} {runno}/C=GB")
    csr = open(f"{work}/dist.csr").read()
    cert = call("POST", "/certificates", {"data": {"type": "certificates",
        "attributes": {"certificateType": "DISTRIBUTION", "csrContent": csr}}}, on_error=CERT_LIMIT_HINT)
    if cert is None:
        fail("Apple did not create a distribution certificate.")
    cert = cert["data"]
    state["certificate"] = cert["id"]; save()
    print(f"Created a temporary Apple Distribution certificate (expires {cert['attributes'].get('expirationDate', '?')[:10]}).")
    open(f"{work}/dist.cer", "wb").write(base64.b64decode(cert["attributes"]["certificateContent"]))

    # Temporary keychain with the key + certificate, usable by codesign without a prompt.
    kc = f"{work}/ci.keychain-db"
    pw = base64.urlsafe_b64encode(os.urandom(18)).decode()
    run("openssl", "x509", "-inform", "DER", "-in", f"{work}/dist.cer", "-out", f"{work}/dist.pem")
    p12 = ["openssl", "pkcs12", "-export", "-inkey", f"{work}/dist.key", "-in", f"{work}/dist.pem",
           "-out", f"{work}/dist.p12", "-passout", f"pass:{pw}"]
    if subprocess.run(p12 + ["-legacy"], capture_output=True).returncode != 0:
        run(*p12)
    run("security", "create-keychain", "-p", pw, kc)
    run("security", "set-keychain-settings", "-lut", "21600", kc)
    run("security", "unlock-keychain", "-p", pw, kc)
    run("security", "import", f"{work}/dist.p12", "-k", kc, "-P", pw, "-T", "/usr/bin/codesign", "-T", "/usr/bin/security")
    run("security", "set-key-partition-list", "-S", "apple-tool:,apple:,codesign:", "-s", "-k", pw, kc)
    existing = [l.strip().strip('"') for l in run("security", "list-keychains", "-d", "user").splitlines() if l.strip()]
    run("security", "list-keychains", "-d", "user", "-s", kc, *existing)
    os.remove(f"{work}/dist.key"); os.remove(f"{work}/dist.p12")
    state["keychain"] = kc; save()

    # App Store profile for the app (Phase 2 adds one per AUv3).
    dirs = [os.path.expanduser("~/Library/MobileDevice/Provisioning Profiles"),
            os.path.expanduser("~/Library/Developer/Xcode/UserData/Provisioning Profiles")]
    for d in dirs:
        os.makedirs(d, exist_ok=True)
    name = f"{CI_NAME} {runno} app"
    p = call("POST", "/profiles", {"data": {"type": "profiles",
        "attributes": {"name": name, "profileType": "IOS_APP_STORE"},
        "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": app_bid}},
                          "certificates": {"data": [{"type": "certificates", "id": cert["id"]}]}}}})["data"]
    state["profiles"].append(p["id"]); save()
    raw = base64.b64decode(p["attributes"]["profileContent"])
    for d in dirs:
        open(f"{d}/{p['attributes']['uuid']}.mobileprovision", "wb").write(raw)
    print(f"Profile ready for {APP_ID}: {name}")

    with open(os.environ["GITHUB_ENV"], "a") as env:
        env.write(f"VV_APP_PROFILE={name}\n")
    plist = {"method": "app-store-connect", "destination": "export", "teamID": os.environ["APPLE_TEAM_ID"],
             "signingStyle": "manual", "signingCertificate": "Apple Distribution",
             "provisioningProfiles": {APP_ID: name},
             "uploadSymbols": True, "manageAppVersionAndBuildNumber": False}
    plistlib.dump(plist, open(f"{work}/ExportOptions.plist", "wb"))
    print("Signing is ready.")


def cleanup(work):
    try:
        state = json.load(open(f"{work}/state.json"))
    except (OSError, ValueError):
        return
    for pid in state.get("profiles", []):
        call("DELETE", f"/profiles/{pid}", ok_missing=True)
    if state.get("certificate"):
        call("DELETE", f"/certificates/{state['certificate']}", ok_missing=True)
        print("Revoked the temporary certificate and deleted its profiles.")
    if state.get("keychain"):
        subprocess.run(["security", "delete-keychain", state["keychain"]], capture_output=True)


if __name__ == "__main__":
    {"prepare": prepare, "cleanup": cleanup}[sys.argv[1]](sys.argv[2])
