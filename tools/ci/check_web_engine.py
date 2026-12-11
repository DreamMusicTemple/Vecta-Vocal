#!/usr/bin/env python3
"""Sanity check of the web engine the iOS app bundles (index.html).

    check_web_engine.py index.html

Fails if the file is missing, if the AudioWorklet processor the app needs is
not in it, or if any inline <script> stops parsing (checked with Node when it
is installed). Runs on Linux in a few seconds, before the Mac job starts.
"""
import os, re, shutil, subprocess, sys, tempfile

path = sys.argv[1]
if not os.path.isfile(path):
    print(f"::error::{path} is missing — the app bundles it as its engine."); sys.exit(1)
html = open(path, encoding="utf-8").read()
print(f"{path}: {len(html):,} characters")

ok = True
if "registerProcessor('vecta-vocal'" not in html and 'registerProcessor("vecta-vocal"' not in html:
    print("::error::The AudioWorklet processor 'vecta-vocal' is not registered in index.html."); ok = False
for needle in ("Vektur Vocal", "AudioWorklet"):
    if needle not in html:
        print(f"::error::index.html no longer mentions {needle!r}."); ok = False
if re.search(r'(src|href)="https?://', html):
    print("::warning::index.html loads something from the network; the app works offline only if everything is inline.")

node = shutil.which("node")
scripts = re.findall(r"<script(?![^>]*type=\"text/plain\")[^>]*>(.*?)</script>", html, re.S)
if node:
    for i, src in enumerate(scripts):
        with tempfile.NamedTemporaryFile("w", suffix=".js", delete=False) as f:
            f.write(src)
        r = subprocess.run([node, "--check", f.name], capture_output=True, text=True)
        os.unlink(f.name)
        if r.returncode != 0:
            print(f"::error::Inline script {i + 1} does not parse: {r.stderr.strip().splitlines()[-1] if r.stderr.strip() else '?'}"); ok = False
    print(f"Parsed {len(scripts)} inline script(s) with Node.")
sys.exit(0 if ok else 1)
