#!/usr/bin/env python3
"""Writes the App Store Connect .p8 in the exact PEM layout Xcode expects,
whatever happened to its line breaks when it was pasted into the secret.
Prints only the shape of the input, never the key."""
import os, re, sys

raw = os.environ.get("ASC_PRIVATE_KEY", "")
path = sys.argv[1]
shape = (f"{len(raw.splitlines())} lines, CR {'yes' if chr(13) in raw else 'no'}, "
         f"literal \\n {'yes' if chr(92) + 'n' in raw else 'no'}, leading/trailing spaces {'yes' if raw != raw.strip() else 'no'}")
print(f"Private key secret: {shape}")
body = raw.replace("\\n", "\n").replace("\r", "")
m = re.search(r"-----BEGIN PRIVATE KEY-----(.*?)-----END PRIVATE KEY-----", body, re.S)
if not m:
    print("::error::VEKTUR_VOCAL_ASC_PRIVATE_KEY has no BEGIN/END PRIVATE KEY lines."); sys.exit(1)
b64 = re.sub(r"[^A-Za-z0-9+/=]", "", m.group(1))
pem = "-----BEGIN PRIVATE KEY-----\n" + "\n".join(b64[i:i + 64] for i in range(0, len(b64), 64)) + "\n-----END PRIVATE KEY-----\n"
with open(path, "w") as f: f.write(pem)
os.chmod(path, 0o600)
print(f"Wrote the key file ({len(b64)} base64 characters, {len(pem.splitlines())} lines).")
