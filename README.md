# Vektur Vocal

Vocal synthesiser by **Dream Music Temple**. Standalone app for iPhone, iPad and Mac, plus two Audio Unit v3 plug-ins in one extension. C++17 sound engine, Objective-C++ bridge, Swift and SwiftUI for the audio unit and interface.

| | Type / subtype / manufacturer | Name |
| --- | --- | --- |
| Instrument | `aumu` `VVoc` `DMTc` | Dream Music Temple: Vektur Vocal |
| Music effect (audio in + MIDI) | `aumf` `VVfx` `DMTc` | Dream Music Temple: Vektur Vocal FX |

- Bundle identifiers: `com.dreammusictemple.vekturvocal` (app), `com.dreammusictemple.vekturvocal.AUv3` (extension)
- Minimum systems: iOS and iPadOS 16, macOS 13
- Preset banks: **User Artist** (yours) and **DMT CYMATICS** (109 factory presets)

## What has and has not been tested

This project was written on a Linux machine with no Xcode.

| Part | Status |
| --- | --- |
| C++ engine (`DSP/`) | Compiles with GCC and Clang, warnings on. `Tests/render_test.cpp` renders every engine, reverb, delay, microphone, the five new effects at extreme settings, all effects at once in reversed order, chain reordering, latch, per-layer bend, Scale Lock (block, snap, scale change while held), vocoder from audio input, audio passing through with no notes, all 13 microphones and 14 speakers, every arpeggiator mode, arpeggiator timing at two tempos, vector corner isolation, recording a vector loop, and saving and restoring it, the six LFOs' default rates, tempo sync, Hold, Sample & Hold and a drawn shape, modulation wires (and refusing switches as destinations), MIDI Learn mapping (linear and logarithmic controls, unlearn), the three master frequencies (220 / 216 / 222 Hz for A3), and the Singer: clip text round trip, lyrics-only clips getting spoken notes, all twelve voices speaking a sentence (with and without choir), sung pitch (A3 at 220 Hz), vowel formants ("ee" brighter than "ah"), clip launch on the next beat and next bar, following the host's transport (silent until it plays, bar 1 aligned, silent when it stops), and keys singing lyrics with the layers silent. All pass: no NaNs, no clipping, silence after release. |
| Render thread | Audited: no allocation, locking, logging or Objective-C/Swift calls during rendering. Every buffer is allocated in `prepare`. MIDI from the interface goes through a lock-free queue. |
| Web version (`Web/`) | The JavaScript engine matches the C++ engine on every feature (correlation above 0.97, level within 0.5%; the new microphones, speakers, arpeggiator and vectors match at 1.000 except swing, 0.969, where one note lands a control block later). The lyric dictionary and spelling rules are copied from the C++ source at build time, and every syllable of a test corpus comes out identical; the Singer matches C++ at 0.998 for robot voices and 0.92 to 0.99 (level envelope) for human voices, whose random pitch jitter drifts apart in floating point. Tested in Chromium at iPad, iPhone and Mac sizes: all 109 factory presets sound and load their wires, LFO shapes, vector loops and clips; the Sing page (typing lyrics, Speak it, adding, moving, resizing and double-tap deleting notes, two-finger pan and axis-aware pinch zoom by touch, clip launch, keys singing lyrics, clips kept across a reload); Mod page with six LFOs and the shape editor, long-hold source menu, wire list, MIDI Learn and Unlearn, master frequency, single-preset export and import, arpeggiator, vector pad and recording, speakers, all six interface designs, hide/show keys, latch, Scale Lock, chain reorder, live input, preset and session save and reload, manual. No errors. |
| Parameter names | Script-checked: every name used by the interfaces and presets exists in the engine (415 parameters per instance, every preset value and every factory wire in range). |
| Swift, SwiftUI and Objective-C++ | **Not compiled.** Expect some compiler errors on the first Xcode build. |
| Device, hosts, `auval`, App Review | **Not done.** See the checklist below. |

## Build it on a Mac

1. Install **Xcode** and open it once.
2. Install **XcodeGen**: `brew install xcodegen`.
3. In this folder run `xcodegen generate`, then open `VekturVocal.xcodeproj`.
4. In each of the four targets, open **Signing & Capabilities** and choose your team.
5. Run `VekturVocal_iOS` on an iPad or iPhone, or `VekturVocal_macOS` on the Mac.
6. Both plug-ins install with the app. Validate on the Mac with
   `auval -v aumu VVoc DMTc` and `auval -v aumf VVfx DMTc`.

Engine test on any computer:

```
cd Tests
c++ -std=c++17 -O2 -I../DSP render_test.cpp ../DSP/VVEngine.cpp ../DSP/VVParams.cpp -o render_test && ./render_test
```

## Layout

```
DSP/        Portable C++17 engine
  VVParams   Parameter table (addresses, names, ranges, defaults)
  VVSynth    Four voice engines, autotune, extra voices, scale library
  VVFx       Microphone and speaker models, pop tamer, de-esser, EQ, delay, reverb, limiter
  VVFx2      Ensemble chorus, spectral, granular, glitch, Haas, vocoder input analysis
  VVPerform  Arpeggiator and vector path recorder (beat-based, no allocation)
  VVMod      Six LFOs, hand-drawn LFO tables (quadratic bezier), modulation sources
  VVEngine   Voices, MIDI, transport (host beat or own tempo), latch, Scale Lock, arpeggiator, vectors, chain order, mixing, metering
Bridge/     Objective-C++ wrapper and the real-time render block (pulls host audio for the FX version)
Shared/     Audio unit class, presets, manual (Manual.json), themes (Theme.swift), the whole SwiftUI interface including VectorsView
App/        Standalone app: audio session, live input, CoreMIDI, face control
AUv3/       Extension entry point (serves both plug-ins)
Config/     Info.plists and entitlements
Resources/  App icon, privacy manifest
Tests/      Offline engine test
Web/        Web test version (index.html), privacy policy page (privacy.html), build script
```

## Apple review checklist

Already handled in the code:

- **Container app + extension.** One app embedding one AUv3 extension that serves the instrument and the effect.
- **Real-time safety.** See the audit above. The render block captures only a C++ pointer.
- **Interruptions.** Calls, alarms and other apps: held notes stop when the interruption starts and the engine restarts when it ends. Route changes (headphones, Bluetooth) rebuild the audio graph; live input switches off if headphones are removed, to avoid feedback. Media-services reset builds a new engine. Returning from the background restarts audio if the system stopped it. Face control stops when the camera is interrupted.
- **Host window sizes.** `supportedViewConfigurations` accepts every size; all pages reflow from narrow racks to full screen.
- **State.** `fullState` saves every parameter, the vowel sequence, the chain order, the recorded vector loop, modulation wires, hand-drawn LFO shapes, MIDI Learn mappings, master frequency, quality, polyphony, preset name and notes, and the Sing page's eight clips (lyrics, notes, glides, vibrato, names, lengths, loop) and selected clip, so AUM, Cubasis, GarageBand and Logic restore all of it with the project. Factory presets are exposed to hosts; user presets are supported.
- **Instantiation.** The audio unit initialises without blocking (no file or network I/O); the interface is built on the main queue once the host shows the view.
- **Public frameworks only.** AVFoundation, AudioToolbox, CoreAudioKit, CoreMIDI, ARKit, SwiftUI.
- **Privacy.** Camera and microphone usage text in Info.plist; privacy manifest declares no tracking and no collected data; `Web/privacy.html` is a ready privacy policy page. Mac app sandbox has the audio-input entitlement.
- **Guideline 4.3 (similarity).** The look is Dream Music Temple's own: hardware panels with screws, knurled knobs with lit notches, LED buttons. The chorus is described as an "ensemble chorus" with no other company's product names, and the microphone models are named by type.
- **Guideline 2.3 (no placeholder content).** No placeholder text in the app. The only placeholder is the contact email in `Web/privacy.html`: replace `[YOUR CONTACT EMAIL]` before publishing.

Still to do, by you:

1. Publish `Web/privacy.html` (for example on GitHub Pages next to the web version) and enter its address as the Privacy Policy URL in App Store Connect. Use the web version or the repository as the Support URL.
2. Fill in the App Privacy questionnaire: Data Not Collected.
3. **App Group.** The iOS targets request `group.com.dreammusictemple.vekturvocal` so app and plug-ins share User Artist presets. If signing complains, remove the App Groups capability from both iOS targets.
4. Run both `auval` commands, then test in GarageBand, Logic Pro, AUM and Cubasis: load, play, automate, save and reopen a project, resize the plug-in window.
5. On an iPhone and iPad, test the interruption list in the brief: background and return (with face control and live input on), a phone call or Siri, and plugging/unplugging headphones and Bluetooth repeatedly.
6. Screenshots, description, keywords and age rating in App Store Connect.

## Notes for development

- Modulation: the audio thread reads parameters through `eff_`, refreshed every control block as the stored value plus each wire's source × amount in control (0...1) space, logarithmic for frequencies and times. Switches and menus are never modulated and read the stored value directly. Wires live in 64 fixed atomic slots; a custom LFO shape is staged by the main thread and taken up by the next render.
- MIDI Learn maps controllers 0...119 (any channel) to parameters in the engine, so it works in hosts. The interface watches the engine's last-controller counter while learning, and polls learned parameters to show their values and notify the host.
- Master frequency multiplies every oscillator frequency after autotune (1, 432/440, 444/440), so scales and autotune stay correct.
- Presets export as `.vvpreset` (JSON, format `VekturVocalPreset`, version 2). The native app and the web version read each other's files. The macOS targets have the user-selected file entitlement for this.

- Timing: the render block reads the host's tempo and beat position (`musicalContextBlock`). While the beat moves the engine treats the host as playing, so the arpeggiator snaps to the step grid and vector recording waits for the next bar. With no host (the standalone app) it runs freely at the Tempo parameter.
- A vector path restored from a preset or host session is staged by the main thread and taken up by the next render, so restoring while audio runs is safe.
- Themes: `ThemeModel.shared` holds the choice; `Theme` reads the current palette and the root view rebuilds with `.id(theme.style)`. Each design has a knob style (machined, chrome, wood, mecha, porcelain, blueprint) drawn in `Knob`. Theme pictures live in `Shared/ThemeArt.xcassets` (bundled with the app and the plug-in) and in `Web/src/art/` (embedded by `build.py`). The robot theme's manga pages are pre-blended in vivid light over the panel colour, because neither SwiftUI nor CSS offers a vivid-light blend mode.
- Pages pack their panels with a masonry layout (`MasonryLayout` in Swift, `masonry()` in the web version): each panel goes into the shortest column so there are no row gaps.

- Every effect except the microphone has its own On switch; the microphone is bypassed by choosing Off.
- Spectral adds 1024 samples (about 21 ms) of delay to the whole signal while it is on. The plug-in reports zero latency because the delay only exists while that module is on.
- Scale Lock works on incoming keys, so it applies to the on-screen keyboard, MIDI controllers and host tracks. Each key remembers the note it started, so changing the scale while holding a note never leaves it hanging.
- If you change the C++ engine, make the same change in `Web/src/dsp.js`, then run `python3 Web/build.py`.
- Singer (`DSP/VVLyrics.hpp`, `DSP/VVSinger.hpp`): lyrics become syllables through a dictionary of about 180 words and about 300 letter-to-sound rules (in the style of the 1976 NRL rules), then a formant synthesiser sings them: a Rosenberg glottal pulse (blended with a band-limited sawtooth for robots), five cascade resonators, band-passed noise for fricatives, closure plus burst plus aspiration for plosives, diphthong off-glides, and smoothing between sounds. Up to four throats (lead and choir) and a robotic finish (ring modulation, comb, sample-and-hold). Clips are compiled on the main thread and swapped in with a lock-free staging slot per clip; the clip player launches on the next beat or bar and, with Follow host, lines bar 1 up with the host's bars and stops with the transport. Clip text: `name|bars|loop|lyrics|start:length:pitch:velocity:glide:vibrato,...`, clips joined with `~` in presets (`VVPreset.clips`) and host state (`clips`, `selectedClip`). A preset clip with lyrics and no notes is given spoken notes when it loads.
- Chord generator (`DSP/VVChords.hpp`): progressions are generated on the main thread from a seed (an integer xorshift shared with the web version, so a seed gives identical chords everywhere): functional-harmony moves between scale degrees, 4- or 8-bar phrases with cadences, and song forms (A A' B A' ...) up to 128 bars. Chords are stored as scale degrees plus offset, quality, suspension, extensions, inversion and octave, so they follow the key and scale; extensions marked Auto follow the live Density dial. The chord player voices each chord for the smoothest move from the last, schedules humanised, naturalised note-ons and legato tails (holding common tones), and plays them into the keys on channel 16. Text: `bars|seed|start:len:degree:offset:quality:sus:ext:inv:oct,...`, saved in presets (`chords`) and host state.
- Key zones (`l*_zone_lo`, `l*_zone_hi`, `zones_on`), the pro vocoder controls (`l*_voc_*`), master frequency (`tuning`) and polyphony are parameters, so presets and hosts save them. Learned MIDI controllers are saved per preset (`midiMap`). Only the interface design and quality are global.

## TestFlight (no Mac needed)

0. Once: developer.apple.com → Identifiers → App Groups → + →
   `group.com.dreammusictemple.vekturvocal` (the app and the AUv3 share
   presets through it; Apple's API can't create it for you).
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

Each run signs the app and its AUv3 with a temporary certificate named
`Vektur Vocal CI <run>` and revokes it afterwards. If the App Group is not yet
ticked on both App IDs, the signing step stops and says exactly what to tick. All names are unique to this app — see
[docs/SIGNING_NAMES.md](docs/SIGNING_NAMES.md) for every app's names.
