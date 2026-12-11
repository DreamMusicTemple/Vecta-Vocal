#!/usr/bin/env python3
"""Builds Web/index.html, a single-file web test version of Vektur Vocal.

Factory presets and the user manual are read from the Swift sources so the web version
always matches the native app. Run:  python3 Web/build.py
"""
import base64, datetime, io, json, pathlib, re, struct, textwrap, wave

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "Web" / "src"


def vector_through(points, bars):
    """Same as VectorPath.through in Swift: smooth steps between key positions, 16 points per beat."""
    beats = bars * 4
    total = beats * 16
    xy = []
    for i in range(total):
        f = i / total * len(points)
        a, b = points[int(f) % len(points)], points[(int(f) + 1) % len(points)]
        t = f - int(f)
        s = t * t * (3 - 2 * t)
        xy += [round(a[0] + (b[0] - a[0]) * s, 4), round(a[1] + (b[1] - a[1]) * s, 4)]
    return {"xy": xy, "lengthBeats": beats, "playing": True}


def factory_presets():
    s = (ROOT / "Shared" / "FactoryPresets.swift").read_text()
    out = []
    pattern = re.compile(r'make\((\d+), "([^"]+)", "((?:[^"\\]|\\.)*)",(?:\s*sequence: "([^"]*)",)?(?:\s*chain: "([^"]*)",)?'
                         r'(?:\s*vector: VectorPath\.through\(\[([^\]]*)\], bars: (\d+)\),)?'
                         r'(?:\s*wires: "([^"]*)",)?(?:\s*shapes: "([^"]*)",)?(?:\s*clips: "((?:[^"\\]|\\.)*)",)?(?:\s*chords: "([^"]*)",)? \[([\s\S]*?)\]\),')
    for m in pattern.finditer(s):
        values = {k: float(v) for k, v in re.findall(r'"([a-z0-9_]+)": (-?[0-9.]+)', m.group(12))}
        preset = {
            "id": "dmt-cymatics-%02d" % int(m.group(1)), "name": m.group(2), "notes": m.group(3).replace('\\"', '"'),
            "bank": "DMT CYMATICS", "artist": "DMT CYMATICS", "values": values, "vowelSequence": m.group(4) or "A E I O U", "chainOrder": m.group(5),
        }
        if m.group(6):
            keys = [(float(x), float(y)) for x, y in re.findall(r'\((-?[0-9.]+), (-?[0-9.]+)\)', m.group(6))]
            preset["vectorPath"] = vector_through(keys, int(m.group(7)))
        if m.group(8): preset["modWires"] = m.group(8)
        if m.group(9): preset["lfoShapes"] = m.group(9)
        if m.group(10): preset["clips"] = m.group(10).replace('\\"', '"')
        if m.group(11): preset["chords"] = m.group(11)
        out.append(preset)
    assert len(out) == 109, "expected 109 factory presets, found %d" % len(out)
    return out


def manual():
    chapters = json.loads((ROOT / "Shared" / "Manual.json").read_text())
    assert len(chapters) >= 10, "manual chapters not found"
    chapters.append({"title": "%d. About this web version" % (len(chapters) + 1), "sections": [
        {"title": "What it is", "body": "This page is a test version of Vektur Vocal for trying the sound and the controls in a browser before the native app is built. It runs the same engine, ported line for line from the C++ code, with the same presets, pages and settings."},
        {"title": "Differences from the app", "body": textwrap.dedent("""\
            • Presets are kept in this browser. Use Export User Artist in the preset browser to back them up, and Import to load them on another device.
            • MIDI controllers work in Chrome and Edge (Web MIDI). Safari has no Web MIDI, so use the on-screen keys or the computer keys A W S E D F T G Y H U J K O L P and ; with Z and X to change octave.
            • There is no host, so the arpeggiator, vector recorder, Sing clips, delay sync and Glitch follow the Tempo control (Follow host has no effect here) (on the Voice, Vectors and FX pages).
            • Live input uses the browser's microphone permission.
            • Face control uses the camera through Google's MediaPipe face model, loaded from the internet the first time. It is experimental here and works on most devices with a front camera.
            • Audio latency in a browser is higher than in the native app.""")},
    ]})
    return chapters


def inline_art(css):
    """Theme pictures referenced as url(art/...) in the stylesheet are embedded so index.html stays one file."""
    def data(m):
        path = SRC / "art" / m.group(1)
        mime = "image/png" if path.suffix == ".png" else "image/jpeg"
        return "url(data:%s;base64,%s)" % (mime, base64.b64encode(path.read_bytes()).decode())
    return re.sub(r"url\(art/([A-Za-z0-9_.-]+)\)", data, css)


def silent_wav():
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(8000)
        w.writeframes(struct.pack("<800h", *([0] * 800)))
    return "data:audio/wav;base64," + base64.b64encode(buf.getvalue()).decode()


ICON = (
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="14" fill="#0A0B0F"/>'
    '<g stroke-linecap="round" stroke-width="5"><path d="M12 28v8" stroke="#22E4FF"/><path d="M20 22v20" stroke="#FF3DA6"/>'
    '<path d="M28 14v36" stroke="#22E4FF"/><path d="M36 20v24" stroke="#B6FF3C"/><path d="M44 16v32" stroke="#FF3DA6"/>'
    '<path d="M52 26v12" stroke="#FFB020"/></g></svg>'
)

BODY = """
<div class="start" id="start">
  <h1>VEKTUR VOCAL</h1>
  <p>Web test version of the vocal synthesiser by Dream Music Temple. Tap to start audio, then play the keyboard, a MIDI controller or your computer keys.</p>
  <button class="btn filled" id="startBtn" style="--accent:#22E4FF">Start audio</button>
  <p class="note" id="startNote"></p>
</div>
<header class="topbar">
  <div class="brand">VEKTUR VOCAL <span class="badge">WEB TEST</span></div>
  <div class="preset-stepper">
    <button class="icon-btn" id="prevPreset" aria-label="Previous preset"><svg viewBox="0 0 24 24"><path d="M15 5l-7 7 7 7"/></svg></button>
    <button class="preset-name" id="presetBtn" aria-label="Open presets"><b id="presetName">Init Voice</b><small id="presetBank">DMT CYMATICS</small></button>
    <button class="icon-btn" id="nextPreset" aria-label="Next preset"><svg viewBox="0 0 24 24"><path d="M9 5l7 7-7 7"/></svg></button>
  </div>
  <nav class="tabs" role="tablist">
    <button class="tab" role="tab" id="tab-layers">LAYERS</button>
    <button class="tab" role="tab" id="tab-voice">VOICE</button>
    <button class="tab" role="tab" id="tab-sing">SING</button>
    <button class="tab" role="tab" id="tab-chords">CHORDS</button>
    <button class="tab" role="tab" id="tab-vectors">VECTORS</button>
    <button class="tab" role="tab" id="tab-mod">MOD</button>
    <button class="tab" role="tab" id="tab-studio">STUDIO</button>
    <button class="tab" role="tab" id="tab-fx">FX</button>
  </nav>
  <div class="spacer"></div>
  <button class="kbd-toggle" id="kbdBtn" aria-label="Hide keyboard"><svg viewBox="0 0 24 24"><rect x="3" y="5" width="18" height="14" rx="2"/><path d="M8 5v9M12 5v9M16 5v9M8 14v5M12 14v5M16 14v5"/></svg><span id="kbdLabel">HIDE KEYS</span></button>
  <span class="status" id="voices">0 voices</span>
  <button class="icon-btn" id="settingsBtn" aria-label="Settings"><svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M4.2 4.2l2.1 2.1M17.7 17.7l2.1 2.1M2 12h3M19 12h3M4.2 19.8l2.1-2.1M17.7 6.3l2.1-2.1"/></svg></button>
</header>
<main>
  <section class="page" id="page-layers"></section>
  <section class="page" id="page-voice"></section>
  <section class="page" id="page-sing"></section>
  <section class="page" id="page-chords"></section>
  <section class="page" id="page-vectors"></section>
  <section class="page" id="page-mod"></section>
  <section class="page" id="page-studio"></section>
  <section class="page" id="page-fx"></section>
</main>
<svg id="knob-defs" width="0" height="0" style="position:absolute" aria-hidden="true">
  <defs>
    <radialGradient id="kg-body" cx="0.35" cy="0.3" r="0.9"><stop offset="0" style="stop-color:var(--knob-rim)"/><stop offset="1" style="stop-color:var(--knob-body)"/></radialGradient>
    <linearGradient id="kg-cap" x1="0" y1="0" x2="0" y2="1"><stop offset="0" style="stop-color:var(--knob-cap-top)"/><stop offset="0.5" style="stop-color:var(--knob-cap)"/><stop offset="1" style="stop-color:var(--knob-cap-bot)"/></linearGradient>
    <linearGradient id="kg-chrome" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f4f6f8"/><stop offset="0.3" stop-color="#8e949c"/><stop offset="0.5" stop-color="#e2e5e8"/><stop offset="0.75" stop-color="#7d838b"/><stop offset="1" stop-color="#eef0f2"/></linearGradient>
    <radialGradient id="kg-chromecap" cx="0.4" cy="0.35" r="0.8"><stop offset="0" stop-color="#ffffff"/><stop offset="0.55" stop-color="#c9cdd3"/><stop offset="1" stop-color="#8e949c"/></radialGradient>
    <radialGradient id="kg-wood" cx="0.38" cy="0.32" r="0.9"><stop offset="0" style="stop-color:var(--knob-rim)"/><stop offset="1" style="stop-color:var(--knob-body)"/></radialGradient>
    <linearGradient id="kg-mecha" x1="0" y1="0" x2="0" y2="1"><stop offset="0" style="stop-color:var(--knob-cap)"/><stop offset="1" style="stop-color:var(--knob-body)"/></linearGradient>
    <radialGradient id="kg-porc" cx="0.35" cy="0.3" r="0.9"><stop offset="0" stop-color="#ffffff"/><stop offset="1" style="stop-color:var(--knob-body)"/></radialGradient>
    <radialGradient id="kg-porccap" cx="0.35" cy="0.3" r="0.9"><stop offset="0" stop-color="#ffffff"/><stop offset="1" style="stop-color:var(--knob-cap)"/></radialGradient>
    <pattern id="kg-hazard" width="10" height="10" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><rect width="5" height="10" fill="#000"/></pattern>
    <filter id="knob-glow" x="-200%" y="-200%" width="500%" height="500%"><feGaussianBlur stdDeviation="1.6" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
    <filter id="knob-shadow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="2"/></filter>
    <filter id="knob-soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>
    <g id="kb-machined">
      <circle cx="33" cy="34.5" r="21" fill="#000" opacity="0.55" filter="url(#knob-shadow)"/>
      <circle cx="33" cy="33" r="21" fill="url(#kg-body)"/><line x1="49.8" y1="33.0" x2="53.2" y2="33.0" stroke="#000" stroke-opacity="0.55"/><line x1="49.63" y1="35.39" x2="52.99" y2="35.87" stroke="#000" stroke-opacity="0.25"/><line x1="49.12" y1="37.73" x2="52.38" y2="38.69" stroke="#000" stroke-opacity="0.55"/><line x1="48.28" y1="39.98" x2="51.37" y2="41.39" stroke="#000" stroke-opacity="0.25"/><line x1="47.13" y1="42.08" x2="49.99" y2="43.92" stroke="#000" stroke-opacity="0.55"/><line x1="45.7" y1="44.0" x2="48.27" y2="46.23" stroke="#000" stroke-opacity="0.25"/><line x1="44.0" y1="45.7" x2="46.23" y2="48.27" stroke="#000" stroke-opacity="0.55"/><line x1="42.08" y1="47.13" x2="43.92" y2="49.99" stroke="#000" stroke-opacity="0.25"/><line x1="39.98" y1="48.28" x2="41.39" y2="51.37" stroke="#000" stroke-opacity="0.55"/><line x1="37.73" y1="49.12" x2="38.69" y2="52.38" stroke="#000" stroke-opacity="0.25"/><line x1="35.39" y1="49.63" x2="35.87" y2="52.99" stroke="#000" stroke-opacity="0.55"/><line x1="33.0" y1="49.8" x2="33.0" y2="53.2" stroke="#000" stroke-opacity="0.25"/><line x1="30.61" y1="49.63" x2="30.13" y2="52.99" stroke="#000" stroke-opacity="0.55"/><line x1="28.27" y1="49.12" x2="27.31" y2="52.38" stroke="#000" stroke-opacity="0.25"/><line x1="26.02" y1="48.28" x2="24.61" y2="51.37" stroke="#000" stroke-opacity="0.55"/><line x1="23.92" y1="47.13" x2="22.08" y2="49.99" stroke="#000" stroke-opacity="0.25"/><line x1="22.0" y1="45.7" x2="19.77" y2="48.27" stroke="#000" stroke-opacity="0.55"/><line x1="20.3" y1="44.0" x2="17.73" y2="46.23" stroke="#000" stroke-opacity="0.25"/><line x1="18.87" y1="42.08" x2="16.01" y2="43.92" stroke="#000" stroke-opacity="0.55"/><line x1="17.72" y1="39.98" x2="14.63" y2="41.39" stroke="#000" stroke-opacity="0.25"/><line x1="16.88" y1="37.73" x2="13.62" y2="38.69" stroke="#000" stroke-opacity="0.55"/><line x1="16.37" y1="35.39" x2="13.01" y2="35.87" stroke="#000" stroke-opacity="0.25"/><line x1="16.2" y1="33.0" x2="12.8" y2="33.0" stroke="#000" stroke-opacity="0.55"/><line x1="16.37" y1="30.61" x2="13.01" y2="30.13" stroke="#000" stroke-opacity="0.25"/><line x1="16.88" y1="28.27" x2="13.62" y2="27.31" stroke="#000" stroke-opacity="0.55"/><line x1="17.72" y1="26.02" x2="14.63" y2="24.61" stroke="#000" stroke-opacity="0.25"/><line x1="18.87" y1="23.92" x2="16.01" y2="22.08" stroke="#000" stroke-opacity="0.55"/><line x1="20.3" y1="22.0" x2="17.73" y2="19.77" stroke="#000" stroke-opacity="0.25"/><line x1="22.0" y1="20.3" x2="19.77" y2="17.73" stroke="#000" stroke-opacity="0.55"/><line x1="23.92" y1="18.87" x2="22.08" y2="16.01" stroke="#000" stroke-opacity="0.25"/><line x1="26.02" y1="17.72" x2="24.61" y2="14.63" stroke="#000" stroke-opacity="0.55"/><line x1="28.27" y1="16.88" x2="27.31" y2="13.62" stroke="#000" stroke-opacity="0.25"/><line x1="30.61" y1="16.37" x2="30.13" y2="13.01" stroke="#000" stroke-opacity="0.55"/><line x1="33.0" y1="16.2" x2="33.0" y2="12.8" stroke="#000" stroke-opacity="0.25"/><line x1="35.39" y1="16.37" x2="35.87" y2="13.01" stroke="#000" stroke-opacity="0.55"/><line x1="37.73" y1="16.88" x2="38.69" y2="13.62" stroke="#000" stroke-opacity="0.25"/><line x1="39.98" y1="17.72" x2="41.39" y2="14.63" stroke="#000" stroke-opacity="0.55"/><line x1="42.08" y1="18.87" x2="43.92" y2="16.01" stroke="#000" stroke-opacity="0.25"/><line x1="44.0" y1="20.3" x2="46.23" y2="17.73" stroke="#000" stroke-opacity="0.55"/><line x1="45.7" y1="22.0" x2="48.27" y2="19.77" stroke="#000" stroke-opacity="0.25"/><line x1="47.13" y1="23.92" x2="49.99" y2="22.08" stroke="#000" stroke-opacity="0.55"/><line x1="48.28" y1="26.02" x2="51.37" y2="24.61" stroke="#000" stroke-opacity="0.25"/><line x1="49.12" y1="28.27" x2="52.38" y2="27.31" stroke="#000" stroke-opacity="0.55"/><line x1="49.63" y1="30.61" x2="52.99" y2="30.13" stroke="#000" stroke-opacity="0.25"/>
      <circle cx="33" cy="33" r="15.54" fill="url(#kg-cap)" stroke="#000" stroke-opacity="0.8"/>
      <ellipse cx="33" cy="25.23" rx="8.55" ry="5.44" fill="#fff" opacity="0.06"/>
    </g>
    <g id="kb-chrome">
      <circle cx="33" cy="35.5" r="21" fill="#000" opacity="0.6" filter="url(#knob-shadow)"/>
      <circle cx="33" cy="33" r="21" fill="url(#kg-chrome)"/><line x1="49.8" y1="33.0" x2="53.2" y2="33.0" stroke="#000" stroke-opacity="0.35"/><line x1="49.71" y1="34.76" x2="53.09" y2="35.11" stroke="#000" stroke-opacity="0.16"/><line x1="49.43" y1="36.49" x2="52.76" y2="37.2" stroke="#000" stroke-opacity="0.35"/><line x1="48.98" y1="38.19" x2="52.21" y2="39.24" stroke="#000" stroke-opacity="0.16"/><line x1="48.35" y1="39.83" x2="51.45" y2="41.22" stroke="#000" stroke-opacity="0.35"/><line x1="47.55" y1="41.4" x2="50.49" y2="43.1" stroke="#000" stroke-opacity="0.16"/><line x1="46.59" y1="42.87" x2="49.34" y2="44.87" stroke="#000" stroke-opacity="0.35"/><line x1="45.48" y1="44.24" x2="48.01" y2="46.52" stroke="#000" stroke-opacity="0.16"/><line x1="44.24" y1="45.48" x2="46.52" y2="48.01" stroke="#000" stroke-opacity="0.35"/><line x1="42.87" y1="46.59" x2="44.87" y2="49.34" stroke="#000" stroke-opacity="0.16"/><line x1="41.4" y1="47.55" x2="43.1" y2="50.49" stroke="#000" stroke-opacity="0.35"/><line x1="39.83" y1="48.35" x2="41.22" y2="51.45" stroke="#000" stroke-opacity="0.16"/><line x1="38.19" y1="48.98" x2="39.24" y2="52.21" stroke="#000" stroke-opacity="0.35"/><line x1="36.49" y1="49.43" x2="37.2" y2="52.76" stroke="#000" stroke-opacity="0.16"/><line x1="34.76" y1="49.71" x2="35.11" y2="53.09" stroke="#000" stroke-opacity="0.35"/><line x1="33.0" y1="49.8" x2="33.0" y2="53.2" stroke="#000" stroke-opacity="0.16"/><line x1="31.24" y1="49.71" x2="30.89" y2="53.09" stroke="#000" stroke-opacity="0.35"/><line x1="29.51" y1="49.43" x2="28.8" y2="52.76" stroke="#000" stroke-opacity="0.16"/><line x1="27.81" y1="48.98" x2="26.76" y2="52.21" stroke="#000" stroke-opacity="0.35"/><line x1="26.17" y1="48.35" x2="24.78" y2="51.45" stroke="#000" stroke-opacity="0.16"/><line x1="24.6" y1="47.55" x2="22.9" y2="50.49" stroke="#000" stroke-opacity="0.35"/><line x1="23.13" y1="46.59" x2="21.13" y2="49.34" stroke="#000" stroke-opacity="0.16"/><line x1="21.76" y1="45.48" x2="19.48" y2="48.01" stroke="#000" stroke-opacity="0.35"/><line x1="20.52" y1="44.24" x2="17.99" y2="46.52" stroke="#000" stroke-opacity="0.16"/><line x1="19.41" y1="42.87" x2="16.66" y2="44.87" stroke="#000" stroke-opacity="0.35"/><line x1="18.45" y1="41.4" x2="15.51" y2="43.1" stroke="#000" stroke-opacity="0.16"/><line x1="17.65" y1="39.83" x2="14.55" y2="41.22" stroke="#000" stroke-opacity="0.35"/><line x1="17.02" y1="38.19" x2="13.79" y2="39.24" stroke="#000" stroke-opacity="0.16"/><line x1="16.57" y1="36.49" x2="13.24" y2="37.2" stroke="#000" stroke-opacity="0.35"/><line x1="16.29" y1="34.76" x2="12.91" y2="35.11" stroke="#000" stroke-opacity="0.16"/><line x1="16.2" y1="33.0" x2="12.8" y2="33.0" stroke="#000" stroke-opacity="0.35"/><line x1="16.29" y1="31.24" x2="12.91" y2="30.89" stroke="#000" stroke-opacity="0.16"/><line x1="16.57" y1="29.51" x2="13.24" y2="28.8" stroke="#000" stroke-opacity="0.35"/><line x1="17.02" y1="27.81" x2="13.79" y2="26.76" stroke="#000" stroke-opacity="0.16"/><line x1="17.65" y1="26.17" x2="14.55" y2="24.78" stroke="#000" stroke-opacity="0.35"/><line x1="18.45" y1="24.6" x2="15.51" y2="22.9" stroke="#000" stroke-opacity="0.16"/><line x1="19.41" y1="23.13" x2="16.66" y2="21.13" stroke="#000" stroke-opacity="0.35"/><line x1="20.52" y1="21.76" x2="17.99" y2="19.48" stroke="#000" stroke-opacity="0.16"/><line x1="21.76" y1="20.52" x2="19.48" y2="17.99" stroke="#000" stroke-opacity="0.35"/><line x1="23.13" y1="19.41" x2="21.13" y2="16.66" stroke="#000" stroke-opacity="0.16"/><line x1="24.6" y1="18.45" x2="22.9" y2="15.51" stroke="#000" stroke-opacity="0.35"/><line x1="26.17" y1="17.65" x2="24.78" y2="14.55" stroke="#000" stroke-opacity="0.16"/><line x1="27.81" y1="17.02" x2="26.76" y2="13.79" stroke="#000" stroke-opacity="0.35"/><line x1="29.51" y1="16.57" x2="28.8" y2="13.24" stroke="#000" stroke-opacity="0.16"/><line x1="31.24" y1="16.29" x2="30.89" y2="12.91" stroke="#000" stroke-opacity="0.35"/><line x1="33.0" y1="16.2" x2="33.0" y2="12.8" stroke="#000" stroke-opacity="0.16"/><line x1="34.76" y1="16.29" x2="35.11" y2="12.91" stroke="#000" stroke-opacity="0.35"/><line x1="36.49" y1="16.57" x2="37.2" y2="13.24" stroke="#000" stroke-opacity="0.16"/><line x1="38.19" y1="17.02" x2="39.24" y2="13.79" stroke="#000" stroke-opacity="0.35"/><line x1="39.83" y1="17.65" x2="41.22" y2="14.55" stroke="#000" stroke-opacity="0.16"/><line x1="41.4" y1="18.45" x2="43.1" y2="15.51" stroke="#000" stroke-opacity="0.35"/><line x1="42.87" y1="19.41" x2="44.87" y2="16.66" stroke="#000" stroke-opacity="0.16"/><line x1="44.24" y1="20.52" x2="46.52" y2="17.99" stroke="#000" stroke-opacity="0.35"/><line x1="45.48" y1="21.76" x2="48.01" y2="19.48" stroke="#000" stroke-opacity="0.16"/><line x1="46.59" y1="23.13" x2="49.34" y2="21.13" stroke="#000" stroke-opacity="0.35"/><line x1="47.55" y1="24.6" x2="50.49" y2="22.9" stroke="#000" stroke-opacity="0.16"/><line x1="48.35" y1="26.17" x2="51.45" y2="24.78" stroke="#000" stroke-opacity="0.35"/><line x1="48.98" y1="27.81" x2="52.21" y2="26.76" stroke="#000" stroke-opacity="0.16"/><line x1="49.43" y1="29.51" x2="52.76" y2="28.8" stroke="#000" stroke-opacity="0.35"/><line x1="49.71" y1="31.24" x2="53.09" y2="30.89" stroke="#000" stroke-opacity="0.16"/>
      <circle cx="33" cy="33" r="15.54" fill="url(#kg-chromecap)" stroke="#000" stroke-opacity="0.5"/><circle cx="33" cy="33" r="3.45" fill="none" stroke="#000" stroke-opacity=".07" stroke-width=".6"/><circle cx="33" cy="33" r="6.91" fill="none" stroke="#000" stroke-opacity=".07" stroke-width=".6"/><circle cx="33" cy="33" r="10.36" fill="none" stroke="#000" stroke-opacity=".07" stroke-width=".6"/><circle cx="33" cy="33" r="13.81" fill="none" stroke="#000" stroke-opacity=".07" stroke-width=".6"/>
    </g>
    <g id="kb-wood">
      <circle cx="33" cy="35" r="21" fill="#000" opacity="0.6" filter="url(#knob-shadow)"/>
      <circle cx="33" cy="33" r="21" fill="url(#kg-wood)"/><ellipse cx="33.0" cy="33" rx="5.25" ry="5.04" fill="none" stroke="#000" stroke-opacity=".14"/><ellipse cx="34.2" cy="33" rx="7.56" ry="7.26" fill="none" stroke="#000" stroke-opacity=".14"/><ellipse cx="33.0" cy="33" rx="9.87" ry="9.48" fill="none" stroke="#000" stroke-opacity=".14"/><ellipse cx="34.2" cy="33" rx="12.18" ry="11.69" fill="none" stroke="#000" stroke-opacity=".14"/><ellipse cx="33.0" cy="33" rx="14.49" ry="13.91" fill="none" stroke="#000" stroke-opacity=".14"/><ellipse cx="34.2" cy="33" rx="16.8" ry="16.13" fill="none" stroke="#000" stroke-opacity=".14"/><ellipse cx="33.0" cy="33" rx="19.11" ry="18.35" fill="none" stroke="#000" stroke-opacity=".14"/>
      <circle cx="33" cy="33" r="21" fill="none" stroke="#000" stroke-opacity="0.55"/>
    </g>
    <g id="kb-mecha">
      <polygon points="54.4,44.04 43.04,55.4 26.96,55.4 15.6,44.04 15.6,27.96 26.96,16.6 43.04,16.6 54.4,27.96" fill="#000"/>
      <polygon points="52.4,41.04 41.04,52.4 24.96,52.4 13.6,41.04 13.6,24.96 24.96,13.6 41.04,13.6 52.4,24.96" style="fill:var(--knob-body)"/>
      <polygon points="49.69,39.91 39.91,49.69 26.09,49.69 16.31,39.91 16.31,26.09 26.09,16.31 39.91,16.31 49.69,26.09" style="fill:var(--cyan)"/>
      <polygon points="49.69,39.91 39.91,49.69 26.09,49.69 16.31,39.91 16.31,26.09 26.09,16.31 39.91,16.31 49.69,26.09" fill="url(#kg-hazard)"/>
      <polygon points="46.64,38.65 38.65,46.64 27.35,46.64 19.36,38.65 19.36,27.35 27.35,19.36 38.65,19.36 46.64,27.35" fill="url(#kg-mecha)" stroke="#000" stroke-width="2"/>
      <polygon points="52.4,41.04 41.04,52.4 24.96,52.4 13.6,41.04 13.6,24.96 24.96,13.6 41.04,13.6 52.4,24.96" fill="none" stroke="#000" stroke-width="2"/>
    </g>
    <g id="kb-blueprint">
      <circle cx="33" cy="33" r="21" fill="none" stroke="#fff" stroke-width="1.3"/>
      <circle cx="33" cy="33" r="15.54" fill="none" stroke="#fff" stroke-opacity="0.7" stroke-width="0.8" stroke-dasharray="2 2"/>
      <circle cx="33" cy="33" r="2" fill="none" stroke="#fff" stroke-width="0.8"/>
      <path d="M8 33H26.7M39.3 33H58M33 8V26.7M33 39.3V58" stroke="#fff" stroke-opacity="0.55" stroke-width="0.6" stroke-dasharray="4 1.5 1 1.5"/>
    </g>
    <g id="kb-porcelain">
      <circle cx="33" cy="36" r="21" fill="rgb(40,70,100)" opacity="0.35" filter="url(#knob-soft)"/>
      <circle cx="33" cy="33" r="21" fill="url(#kg-porc)" style="stroke:var(--border)"/>
      <circle cx="33" cy="33" r="15.54" fill="url(#kg-porccap)" style="stroke:var(--border)" stroke-opacity="0.7" stroke-width="0.8"/>
    </g>
  </defs>
</svg>
<div class="keyboard-wrap" id="kbd">
  <div class="perf" id="perf"></div>
  <div class="oct"><button id="octUp" aria-label="Octave up">+</button><span id="octLabel">C3</span><button id="octDown" aria-label="Octave down">−</button></div>
  <div class="keys" id="keys" aria-label="Keyboard"></div>
</div>
<div class="overlay" id="presetSheet" role="dialog" aria-label="Presets">
  <div class="sheet"><div class="sheet-head"><h2>PRESETS</h2><button class="btn filled" id="presetDone" style="--accent:#22E4FF">Done</button></div>
  <div class="sheet-body" id="presetBody"></div></div>
</div>
<div class="overlay" id="settingsSheet" role="dialog" aria-label="Settings">
  <div class="sheet"><div class="sheet-head"><h2>SETTINGS</h2><button class="btn filled" id="settingsDone" style="--accent:#22E4FF">Done</button></div>
  <div class="sheet-body single" id="settingsBody"></div></div>
</div>
<div class="learn-bar" id="learnBar" role="status"><span id="learnText"></span><button class="btn filled" id="learnDone" style="--accent:var(--lime)">Done</button></div>
<div class="toast" id="toast" role="status"></div>
<audio id="unmute" src="__SILENT__" playsinline></audio>
"""


def main():
    import gen_lyrics
    print("lyric data: %d words, %d rules" % gen_lyrics.run())
    dsp = (SRC / "dsp.js").read_text()
    assert "</script" not in dsp
    html = f"""<!doctype html>
<html lang="en" data-theme="neon">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#0A0B0F">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black">
<title>Vektur Vocal</title>
<link rel="icon" href="data:image/svg+xml;base64,{base64.b64encode(ICON.encode()).decode()}">
<style>
{inline_art((SRC / "style.css").read_text())}
</style>
</head>
<body>
{BODY.replace("__SILENT__", silent_wav())}
<script id="dsp-src" type="text/plain">
{dsp}
</script>
<script>
const FACTORY_PRESETS = {json.dumps(factory_presets())};
const MANUAL = {json.dumps(manual())};
const BUILD_DATE = "{datetime.date.today().isoformat()}";
</script>
<script>
{(SRC / "app.js").read_text()}
</script>
</body>
</html>
"""
    out = ROOT / "Web" / "index.html"
    out.write_text(html)
    print("wrote", out, len(html) // 1024, "KB")


if __name__ == "__main__":
    main()
