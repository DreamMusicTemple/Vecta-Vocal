# Vektur Vocal

Vocal synthesiser by Dream Music Temple: vocoder, formant and autotune layers.

- `index.html` — the web version (interface + AudioWorklet DSP, self-contained).
- Native iPhone/iPad app (Xcode, Swift) — Phase 1 hosts the same engine in a
  `WKWebView`, so the TestFlight build sounds exactly like the web version.
  Phase 2: the AUv3 instrument and **Vektur Vocal FX** on a native engine.

## Build locally (Mac, Xcode 27)

```sh
brew install xcodegen
xcodegen generate          # makes VekturVocal.xcodeproj from project.yml
open VekturVocal.xcodeproj
```

Put your Team ID in `Config/Shared.xcconfig` (`DEVELOPMENT_TEAM`), pick the
**VekturVocal** scheme and run on a device or simulator.

## TestFlight (no Mac needed)

1. App Store Connect → Users and Access → Integrations → create an API key
   named **Vektur Vocal CI** with the **Admin** role, and download the `.p8`.
2. GitHub → this repo → Settings → Secrets and variables → Actions → add:

   | Secret | Value |
   |---|---|
   | `VEKTUR_VOCAL_ASC_KEY_ID` | the key's Key ID (10 characters) |
   | `VEKTUR_VOCAL_ASC_ISSUER_ID` | the Issuer ID shown above the keys list |
   | `VEKTUR_VOCAL_ASC_PRIVATE_KEY` | the whole `.p8` text, BEGIN/END lines included |
   | `VEKTUR_VOCAL_APPLE_TEAM_ID` | your 10-character Team ID |

3. App Store Connect → Apps → + → New App: iOS, name **Vektur Vocal**,
   bundle ID `com.dreammusictemple.vekturvocal` (if it is not listed yet, run
   the workflow once — it registers the ID — then create the app).
4. Actions → **TestFlight** → Run workflow (or push a tag like `v1.0.0`).

Each run signs with a temporary certificate named `Vektur Vocal CI <run>` and
revokes it afterwards. All names are unique to this app — see
[docs/SIGNING_NAMES.md](docs/SIGNING_NAMES.md) for every app's names.
