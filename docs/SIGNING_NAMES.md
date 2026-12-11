# Signing names for every Dream Music Temple app

Each app has its **own** GitHub secret names, bundle IDs, App Group and
CI certificate/profile names, so no value set for one app can be picked up by
another, and the temporary certificates and profiles each CI run creates in the
shared developer account are always identifiable by app.

Rule: `<APP>` below is the app's display name in capitals with `_`
(e.g. `VEKTUR_VOCAL`). Secrets are always `<APP>_ASC_KEY_ID`,
`<APP>_ASC_ISSUER_ID`, `<APP>_ASC_PRIVATE_KEY`, `<APP>_APPLE_TEAM_ID`.
Workflows read **only** their own app's names — never a bare `ASC_KEY_ID`,
`APPLE_TEAM_ID` or `APP_STORE_CONNECT_*`.

| App (repo) | GitHub secrets prefix | App bundle ID | Extra IDs | App Group | CI certificate CN / profile names | Status |
|---|---|---|---|---|---|---|
| **Vektur Vocal** (Vecta-Vocal) | `VEKTUR_VOCAL_` | `com.dreammusictemple.vekturvocal` | `.AUv3` (instrument + FX in one extension) | `group.com.dreammusictemple.vekturvocal` | `Vektur Vocal CI <run>` / `… app`, `… AUv3` | this repo, set up |
| Vektur Modular (Vektur-Modular) | `VEKTUR_MODULAR_` | `com.dreammusictemple.vekturmodular` | `.auv3` | `group.com.dreammusictemple.vekturmodular.shared` | `Vektur Modular CI <run>` / `… app`, `… AUv3` | in use |
| Vektur VJ (Vecta-VJ) | `VEKTUR_VJ_` | `com.dreammusictemple.vekturvj` | `.auv3`, `.kit` | `group.com.dreammusictemple.vekturvj` | Xcode cloud-managed signing (no custom CN) | in use — **see note** |
| Vektur Vortex (VectaVortex) | `VEKTUR_VORTEX_` | `com.dreammusictemple.vectavortex` | `.auv3` | `group.com.dreammusictemple.vectavortex.shared` | `Vektur Vortex CI <run>` / `… app`, `… AUv3` | proposed (no CI yet) |
| Vektur Drum (Vektur-Drum) | `VEKTUR_DRUM_` | `com.dreammusictemple.vekturdrum` | `.auv3` | `group.com.dreammusictemple.vekturdrum.shared` | `Vektur Drum CI <run>` / `… app`, `… AUv3` | proposed (no CI yet) |
| Vektur Sonic (VectaSonic) | `VEKTUR_SONIC_` | `com.dreammusictemple.vektursonic` | `.auv3` | `group.com.dreammusictemple.vektursonic.shared` | `Vektur Sonic CI <run>` / `… app`, `… AUv3` | proposed (web only today) |

Audio Unit codes (type / subtype / manufacturer must be unique on a device):

| App | Codes |
|---|---|
| Vektur Vocal | `aumu VVoc DMTc` (instrument), `aumf VVfx DMTc` (FX) |
| Vektur Modular | `aumu VkMd DMTm` |
| Vektur Vortex | `aumu Vvtx DMTm` |
| Vektur VJ | `aumf vcvj DMTp` |

All four are distinct today. New apps should pick a new subtype; reusing a
manufacturer code is fine as long as the subtype differs.

Notes

- **Vecta-VJ** currently falls back to generic secret names
  (`ASC_KEY_ID`, `APPLE_TEAM_ID`, `APP_STORE_CONNECT_*`) when its
  `VEKTUR_VJ_*` secrets are empty. Those generic names are the one place two
  apps could clash; removing the fallbacks from its `testflight.yml` makes
  every app strictly isolated.
- Bundle IDs and App Group IDs are permanent once a build is uploaded.
  The ones marked *reserved*/*proposed* are not registered yet; register them
  under exactly these names when each app gets its native build.
- Apple allows only a few Distribution certificates per team at once. Each CI
  run creates one and revokes it at the end, so two apps uploading at the same
  moment can hit the limit; just re-run. A run that is cancelled mid-way can
  leave a `<App> CI <run>` certificate behind — revoke it in
  developer.apple.com → Certificates. The name tells you which app it was.
- One App Store Connect API key per app (named after the app, e.g.
  "Vektur Vocal CI") keeps revocation per-app too. Reusing a single key is
  possible — paste the same values under each app's own secret names — but a
  revoke then stops every app's uploads.
