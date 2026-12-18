# Vektur Vocal — web test version

`index.html` is the whole app in one file: the same sound engine as the native app (ported line for line from `DSP/` to JavaScript and checked against it), the same seven pages (including Sing, which sings or speaks typed lyrics), the 93 DMT CYMATICS presets, the preset browser, settings and the User Manual.

## Put it on GitHub Pages

1. On github.com, create a new repository, for example `VekturVocal`.
2. Choose **Add file › Upload files**, drag in `index.html`, and commit.
3. Open **Settings › Pages**. Under **Build and deployment**, set Source to **Deploy from a branch**, choose `main` and `/ (root)`, and save.
4. After a minute the app is live at `https://<your-account>.github.io/VekturVocal/`.

To update it, upload a new `index.html` over the old one.

## Browsers

- Sound: current Safari (iPhone, iPad, Mac), Chrome, Edge and Firefox.
- MIDI controllers: Chrome and Edge only. Safari has no Web MIDI, so use the on-screen keys or the computer keys.
- Face control: needs the https address from GitHub Pages and camera permission. It loads Google's MediaPipe face model from the internet the first time.

## Rebuilding

The page is generated from `Web/src/` plus the presets and manual in `Shared/`:

```
python3 Web/build.py
```

If you change the C++ engine, make the same change in `Web/src/dsp.js` so the web version still sounds the same. The lyric dictionary and pronunciation rules are copied from `DSP/VVLyrics.hpp` into `dsp.js` automatically each time `build.py` runs (or run `python3 Web/gen_lyrics.py`).

## Privacy policy page

`privacy.html` is the privacy policy for the App Store. Replace `[YOUR CONTACT EMAIL]`, upload it next to `index.html`, and use its address (for example `https://<your-account>.github.io/VekturVocal/privacy.html`) as the Privacy Policy URL in App Store Connect.
