// Vektur Vocal - offline engine test. Builds on any platform:
//   c++ -std=c++17 -O2 -I../DSP render_test.cpp ../DSP/VVEngine.cpp ../DSP/VVParams.cpp -o render_test
// Renders each engine and the effects to WAV files and reports level, stability and speed.
#include <chrono>
#include <cstdio>
#include <string>
#include <vector>
#include "VVEngine.hpp"

using namespace vv;

static void writeWav(const std::string& path, const std::vector<float>& L, const std::vector<float>& R, int sr) {
    FILE* f = std::fopen(path.c_str(), "wb");
    if (!f) return;
    const uint32_t n = (uint32_t)L.size(), bytes = n * 4;
    auto w32 = [&](uint32_t v) { std::fwrite(&v, 4, 1, f); };
    auto w16 = [&](uint16_t v) { std::fwrite(&v, 2, 1, f); };
    std::fwrite("RIFF", 1, 4, f); w32(36 + bytes); std::fwrite("WAVEfmt ", 1, 8, f);
    w32(16); w16(1); w16(2); w32((uint32_t)sr); w32((uint32_t)sr * 4); w16(4); w16(16);
    std::fwrite("data", 1, 4, f); w32(bytes);
    for (uint32_t i = 0; i < n; ++i) {
        w16((uint16_t)(int16_t)(clampf(L[i], -1, 1) * 32767.f));
        w16((uint16_t)(int16_t)(clampf(R[i], -1, 1) * 32767.f));
    }
    std::fclose(f);
}

struct Result { float peak, rms; bool finite; double realtime; };

template <typename Setup, typename Play>
static Result run(const std::string& name, double seconds, Setup setup, Play play, int sr = 48000) {
    Engine* e = new Engine();
    e->prepare(sr);
    setup(*e);
    const int total = (int)(seconds * sr), block = 256;
    std::vector<float> L((size_t)total), R((size_t)total);
    Result r{0, 0, true, 0};
    const auto t0 = std::chrono::steady_clock::now();
    for (int pos = 0; pos < total; pos += block) {
        play(*e, (double)pos / sr, (double)block / sr);
        const int n = std::min(block, total - pos);
        e->render(L.data() + pos, R.data() + pos, n);
    }
    const auto t1 = std::chrono::steady_clock::now();
    double sum = 0;
    for (int i = 0; i < total; ++i) {
        if (!(L[(size_t)i] == L[(size_t)i])) r.finite = false;
        r.peak = std::max(r.peak, std::max(std::fabs(L[(size_t)i]), std::fabs(R[(size_t)i])));
        sum += (double)L[(size_t)i] * L[(size_t)i];
    }
    r.rms = (float)std::sqrt(sum / total);
    r.realtime = seconds / std::chrono::duration<double>(t1 - t0).count();
    std::printf("%-22s peak %6.3f  rms %6.3f  %s  %6.1fx realtime\n", name.c_str(), r.peak, r.rms,
                r.finite ? "finite" : "NaN!", r.realtime);
    writeWav(name + ".wav", L, R, sr);
    delete e;
    return r;
}

// Plays a short phrase: notes given as (start, length, midi note).
struct Ev { double t, len; int note; };
static void phrase(Engine& e, double t, double dt, const std::vector<Ev>& evs) {
    for (const auto& ev : evs) {
        if (ev.t >= t && ev.t < t + dt) e.midi(0x90, (uint8_t)ev.note, 100);
        const double off = ev.t + ev.len;
        if (off >= t && off < t + dt) e.midi(0x80, (uint8_t)ev.note, 0);
    }
}

int main() {
    const std::vector<Ev> melody = {{0.0, 0.7, 57}, {0.8, 0.7, 60}, {1.6, 0.7, 64}, {2.4, 1.4, 62}, {4.0, 1.6, 57}, {4.0, 1.6, 64}, {4.0, 1.6, 69}};
    bool ok = true;
    const char* names[4] = {"engine_formant", "engine_articulatory", "engine_fof", "engine_vocoder"};
    for (int eng = 0; eng < 4; ++eng) {
        Result r = run(names[eng], 7.0,
            [&](Engine& e) { e.setParam(layerAddress(0, L_Engine), (float)eng); },
            [&](Engine& e, double t, double dt) {
                e.setParam(layerAddress(0, L_VowelX), (float)(0.5 + 0.45 * std::sin(t * 1.1)));
                e.setParam(layerAddress(0, L_VowelY), (float)(0.5 + 0.45 * std::cos(t * 0.7)));
                phrase(e, t, dt, melody);
            });
        ok = ok && r.finite && r.peak > 0.02f && r.peak <= 1.0f;
    }
    // all four layers, harmonies, autotune, vowel sequence, delay and shimmer reverb, 8 note chords
    Result full = run("full_stack", 8.0,
        [&](Engine& e) {
            for (int l = 0; l < 4; ++l) {
                e.setParam(layerAddress(l, L_On), 1);
                e.setParam(layerAddress(l, L_TuneOn), 1);
                for (int h = 0; h < 4; ++h) e.setParam(layerAddress(l, L_H1On + h * 4), 1);
                e.setParam(layerAddress(l, L_Level), 0.5f);
            }
            e.setParam(globalAddress(G_DlyOn), 1);
            e.setParam(globalAddress(G_RevType), 4);
            e.setParam(globalAddress(G_MicModel), 1);
            e.setParam(globalAddress(G_VowelSeqOn), 1);
            const int seq[5] = {0, 1, 2, 3, 4};
            e.setVowelSequence(seq, 5);
            e.setQuality(3); e.setPolyphony(16);
        },
        [&](Engine& e, double t, double dt) {
            std::vector<Ev> chords;
            for (int k = 0; k < 8; ++k) chords.push_back({0.1 + 0.05 * k, 5.0, 45 + k * 4});
            phrase(e, t, dt, chords);
        });
    ok = ok && full.finite && full.peak <= 1.0f;

    // every delay and reverb type, every mic, mono legato with glide, high sample rate
    for (int type = 0; type < 6; ++type) {
        Result r = run("reverb_" + std::to_string(type), 4.0,
            [&](Engine& e) { e.setParam(globalAddress(G_RevType), (float)type); e.setParam(globalAddress(G_RevMix), 0.5f);
                             e.setParam(globalAddress(G_DlyOn), 1); e.setParam(globalAddress(G_DlyType), (float)(type % 4));
                             e.setParam(globalAddress(G_MicModel), (float)type);
                             e.setParam(globalAddress(G_Mono), 1); e.setParam(globalAddress(G_Glide), 200); },
            [&](Engine& e, double t, double dt) { phrase(e, t, dt, {{0.0, 1.0, 55}, {0.5, 1.0, 62}, {1.2, 0.5, 67}}); });
        ok = ok && r.finite && r.peak <= 1.0f && r.peak > 0.02f;
    }
    Result hi = run("rate_96k", 3.0, [&](Engine& e) { e.setParam(layerAddress(0, L_Engine), 1); },
                    [&](Engine& e, double t, double dt) { phrase(e, t, dt, melody); }, 96000);
    ok = ok && hi.finite;

    // every new effect on its own at extreme settings, then all together in reversed order
    struct FxCase { const char* name; std::vector<std::pair<int, float>> set; };
    const std::vector<FxCase> fx = {
        {"fx_chorus_I", {{G_ChorusOn, 1}, {G_ChorusMode, 0}, {G_ChorusMix, 1}}},
        {"fx_chorus_I_II", {{G_ChorusOn, 1}, {G_ChorusMode, 2}, {G_ChorusMix, 1}}},
        {"fx_spectral_blur", {{G_SpecOn, 1}, {G_SpecMode, 0}, {G_SpecAmount, 1}, {G_SpecMix, 1}}},
        {"fx_spectral_shift", {{G_SpecOn, 1}, {G_SpecMode, 1}, {G_SpecAmount, 0.75f}, {G_SpecMix, 1}}},
        {"fx_spectral_robot", {{G_SpecOn, 1}, {G_SpecMode, 2}, {G_SpecAmount, 1}, {G_SpecMix, 1}}},
        {"fx_spectral_whisper", {{G_SpecOn, 1}, {G_SpecMode, 3}, {G_SpecAmount, 1}, {G_SpecMix, 1}}},
        {"fx_spectral_gate", {{G_SpecOn, 1}, {G_SpecMode, 4}, {G_SpecAmount, 0.6f}, {G_SpecMix, 1}}},
        {"fx_granular", {{G_GranOn, 1}, {G_GranDensity, 100}, {G_GranSize, 500}, {G_GranPitch, 12}, {G_GranSpray, 1}, {G_GranReverse, 0.5f}, {G_GranMix, 1}}},
        {"fx_granular_down", {{G_GranOn, 1}, {G_GranPitch, -24}, {G_GranSize, 10}, {G_GranMix, 1}}},
        {"fx_glitch", {{G_GlitchOn, 1}, {G_GlitchChance, 1}, {G_GlitchDiv, 3}, {G_GlitchCrush, 1}, {G_GlitchMix, 1}}},
        {"fx_haas", {{G_HaasOn, 1}, {G_HaasTime, 40}}},
    };
    for (const auto& fc : fx) {
        Result r = run(fc.name, 5.0,
            [&](Engine& e) { for (auto& kv : fc.set) e.setParam(globalAddress(kv.first), kv.second); },
            [&](Engine& e, double t, double dt) { phrase(e, t, dt, melody); });
        ok = ok && r.finite && r.peak <= 1.0f && r.peak > 0.02f;
    }
    Result frz = run("fx_spectral_freeze", 5.0,
        [&](Engine& e) { e.setParam(globalAddress(G_SpecOn), 1); e.setParam(globalAddress(G_SpecMix), 1); },
        [&](Engine& e, double t, double dt) {
            if (t >= 1.0 && t < 1.0 + dt) e.setParam(globalAddress(G_SpecFreeze), 1);   // freeze mid-note
            phrase(e, t, dt, {{0.2, 1.2, 60}});
        });
    ok = ok && frz.finite && frz.peak > 0.02f;
    Result allfx = run("fx_all_reversed", 6.0,
        [&](Engine& e) {
            for (auto& fc : fx) for (auto& kv : fc.set) e.setParam(globalAddress(kv.first), kv.second);
            e.setParam(globalAddress(G_SpecFreeze), 0); e.setParam(globalAddress(G_DlyOn), 1);
            int order[M_Count]; for (int i = 0; i < M_Count; ++i) order[i] = M_Count - 1 - i;
            e.setChainOrder(order, M_Count);
            int back[M_Count]; e.chainOrder(back);
            for (int i = 0; i < M_Count; ++i) if (back[i] != order[i]) { std::printf("chain order not stored\n"); ok = false; break; }
            e.setQuality(3); e.setPolyphony(16);
        },
        [&](Engine& e, double t, double dt) {
            std::vector<Ev> chords; for (int k = 0; k < 8; ++k) chords.push_back({0.1 + 0.05 * k, 4.0, 45 + k * 4});
            phrase(e, t, dt, chords);
        });
    ok = ok && allfx.finite && allfx.peak <= 1.0f;
    {   // chain order changes the sound: delay before vs after a heavy glitch
        int orderA[M_Count], orderB[M_Count];
        for (int i = 0; i < M_Count; ++i) orderA[i] = orderB[i] = i;
        std::swap(orderB[M_Glitch], orderB[M_Delay]);
        float diff = 0;
        std::vector<float> out[2];
        for (int v = 0; v < 2; ++v) {
            Engine* e = new Engine(); e->prepare(48000);
            e->setParam(globalAddress(G_GlitchOn), 1); e->setParam(globalAddress(G_GlitchChance), 1); e->setParam(globalAddress(G_GlitchCrush), 0.8f);
            e->setParam(globalAddress(G_DlyOn), 1); e->setParam(globalAddress(G_DlyMix), 0.8f);
            e->setChainOrder(v ? orderB : orderA, M_Count);
            std::vector<float> L(96000), R(96000);
            e->midi(0x90, 60, 100); e->render(L.data(), R.data(), 96000);
            out[v] = L; delete e;
        }
        for (size_t i = 0; i < out[0].size(); ++i) diff = std::max(diff, std::fabs(out[0][i] - out[1][i]));
        std::printf("chain reorder changes output   %s (max diff %.3f)\n", diff > 0.01f ? "yes" : "NO", diff);
        ok = ok && diff > 0.01f;
    }
    {   // latch: note keeps sounding after release, the next chord replaces it, latch off releases
        Engine* e = new Engine(); e->prepare(48000);
        e->setParam(globalAddress(G_Latch), 1); e->setParam(globalAddress(G_RevOn), 0);
        std::vector<float> L(48000), R(48000);
        e->midi(0x90, 60, 100); e->render(L.data(), R.data(), 4800); e->midi(0x80, 60, 0);
        e->render(L.data(), R.data(), 48000);
        const int afterRelease = e->activeVoices();
        e->midi(0x90, 64, 100); e->midi(0x90, 67, 100); e->midi(0x80, 64, 0); e->midi(0x80, 67, 0);
        e->render(L.data(), R.data(), 48000);
        const int chord = e->activeVoices();
        e->setParam(globalAddress(G_Latch), 0);
        for (int k = 0; k < 6; ++k) e->render(L.data(), R.data(), 48000);
        const int off = e->activeVoices();
        std::printf("latch: held after release %d, new chord %d, after latch off %d\n", afterRelease, chord, off);
        ok = ok && afterRelease == 1 && chord == 2 && off == 0;
        delete e;
    }
    {   // pitch bend only moves layers with Bend on
        float f[2];
        for (int v = 0; v < 2; ++v) {
            Engine* e = new Engine(); e->prepare(48000);
            e->setParam(layerAddress(0, L_BendOn), (float)v); e->setParam(layerAddress(0, L_Human), 0);
            e->setParam(globalAddress(G_VibDepth), 0); e->setParam(globalAddress(G_RevOn), 0);
            e->setParam(globalAddress(G_BendRange), 12);
            e->midi(0xE0, 0x7F, 0x7F);   // full bend up
            e->midi(0x90, 57, 100);
            std::vector<float> L(48000), R(48000); e->render(L.data(), R.data(), 48000);
            int zc = 0; for (int i = 24000; i < 48000; ++i) if (L[i - 1] < 0 && L[i] >= 0) ++zc;
            f[v] = zc / 0.5f; delete e;
        }
        std::printf("bend: layer off %.0f Hz, layer on %.0f Hz\n", f[0], f[1]);
        ok = ok && f[1] > f[0] * 1.7f;
    }
    {   // vocoder layer following audio input: silent input gives near silence, loud input gives sound
        float lv[2];
        for (int v = 0; v < 2; ++v) {
            Engine* e = new Engine(); e->prepare(48000);
            e->setParam(layerAddress(0, L_Engine), 3); e->setParam(layerAddress(0, L_VocSource), 1);
            e->setParam(globalAddress(G_InputLevel), 0); e->setParam(globalAddress(G_RevOn), 0);
            std::vector<float> L(48000), R(48000), in(48000);
            Rng r; for (auto& x : in) x = v ? r.bi() * 0.3f : 0.f;
            e->midi(0x90, 48, 100); e->render(L.data(), R.data(), 48000, in.data(), in.data());
            double s = 0; for (int i = 24000; i < 48000; ++i) s += L[i] * L[i];
            lv[v] = (float)std::sqrt(s / 24000); delete e;
        }
        std::printf("vocoder from input: silent %.4f, noise %.4f\n", lv[0], lv[1]);
        ok = ok && lv[1] > 0.02f && lv[0] < lv[1] * 0.05f;
    }
    {   // effect version: audio passes through the chain with no notes playing
        Engine* e = new Engine(); e->prepare(48000);
        std::vector<float> L(48000), R(48000), in(48000);
        for (int i = 0; i < 48000; ++i) in[(size_t)i] = 0.3f * std::sin(kTwoPi * 440.f * (float)i / 48000.f);
        e->render(L.data(), R.data(), 48000, in.data(), in.data());
        float pk = 0; for (int i = 24000; i < 48000; ++i) pk = std::max(pk, std::fabs(L[(size_t)i]));
        std::printf("audio input through the chain: peak %.3f\n", pk);
        ok = ok && pk > 0.05f;
        delete e;
    }

    {   // scale lock: Block ignores out-of-scale keys, Snap moves them; key/scale changes never leave notes hanging
        Engine* e = new Engine(); e->prepare(48000);
        e->setParam(globalAddress(G_RevOn), 0);
        e->setParam(globalAddress(G_Key), 0); e->setParam(globalAddress(G_Scale), 1);   // C major
        std::vector<float> L(48000), R(48000);
        e->setParam(globalAddress(G_ScaleLock), 1);
        e->midi(0x90, 61, 100); e->render(L.data(), R.data(), 4800);                   // C# blocked
        const int blocked = e->activeVoices();
        e->midi(0x80, 61, 0);
        e->setParam(globalAddress(G_ScaleLock), 2);
        e->midi(0x90, 61, 100); e->render(L.data(), R.data(), 4800);                   // C# snapped
        const int snapped = e->activeVoices();
        e->setParam(globalAddress(G_Scale), 4);                                          // change scale while held
        e->midi(0x80, 61, 0);
        for (int k = 0; k < 4; ++k) e->render(L.data(), R.data(), 48000);
        const int after = e->activeVoices();
        std::printf("scale lock: blocked %d, snapped %d, after release %d, %d scales\n", blocked, snapped, after, (int)kNumScales);
        ok = ok && blocked == 0 && snapped == 1 && after == 0 && kNumScales >= 40;
        delete e;
    }

    // every microphone and speaker model
    for (int m = 1; m <= 13; ++m) {
        Result r = run("mic_" + std::to_string(m), 1.5, [&](Engine& e) { e.setParam(globalAddress(G_MicModel), (float)m); e.setParam(globalAddress(G_MicDrive), 1); },
                       [&](Engine& e, double t, double dt) { phrase(e, t, dt, {{0.0, 1.0, 57}, {0.0, 1.0, 64}}); });
        ok = ok && r.finite && r.peak <= 1.0f && r.peak > 0.005f;
    }
    for (int m = 1; m <= 14; ++m) {
        Result r = run("spk_" + std::to_string(m), 1.5, [&](Engine& e) { e.setParam(globalAddress(G_SpkModel), (float)m); e.setParam(globalAddress(G_SpkDrive), 1); },
                       [&](Engine& e, double t, double dt) { phrase(e, t, dt, {{0.0, 1.0, 57}, {0.0, 1.0, 64}}); });
        ok = ok && r.finite && r.peak <= 1.0f && r.peak > 0.005f;
    }
    {   // arpeggiator: count note starts over 2 s at 120 BPM, 1/16 = 8 per second; every mode stays finite
        for (int mode = 0; mode <= 12; ++mode) {
            Engine* e = new Engine(); e->prepare(48000);
            e->setParam(globalAddress(G_ArpOn), 1); e->setParam(globalAddress(G_ArpMode), (float)mode);
            e->setParam(globalAddress(G_ArpOctaves), 2); e->setParam(globalAddress(G_RevOn), 0);
            e->setParam(layerAddress(0, L_Attack), 1); e->setParam(layerAddress(0, L_Release), 5);
            e->midi(0x90, 60, 100); e->midi(0x90, 64, 100); e->midi(0x90, 67, 100);
            std::vector<float> L(96000), R(96000);
            int starts = 0, prev = 0, maxVoices = 0; bool finite = true;
            for (int pos = 0; pos < 96000; pos += 64) {
                e->render(L.data() + pos, R.data() + pos, 64);
                const int v = e->activeVoices(); maxVoices = std::max(maxVoices, v);
                if (v > prev) starts += v - prev;
                prev = v;
            }
            for (float x : L) if (!(x == x)) finite = false;
            if (mode == 0) std::printf("arp up: %d note starts in 2 s (expect about 16)\n", starts);
            ok = ok && finite && (mode == 12 || (starts >= 12 && starts <= 20)) && maxVoices >= 1;
            delete e;
        }
        // chord mode plays all three notes together; releasing the keys stops the arp
        Engine* e = new Engine(); e->prepare(48000);
        e->setParam(globalAddress(G_ArpOn), 1); e->setParam(globalAddress(G_ArpMode), 12); e->setParam(globalAddress(G_RevOn), 0);
        e->setParam(layerAddress(0, L_Attack), 1); e->setParam(layerAddress(0, L_Release), 5);
        e->midi(0x90, 60, 100); e->midi(0x90, 64, 100); e->midi(0x90, 67, 100);
        std::vector<float> L(48000), R(48000);
        e->render(L.data(), R.data(), 2400);
        const int chord = e->activeVoices();
        e->midi(0x80, 60, 0); e->midi(0x80, 64, 0); e->midi(0x80, 67, 0);
        for (int k = 0; k < 4; ++k) e->render(L.data(), R.data(), 48000);
        std::printf("arp chord: %d voices, after release %d\n", chord, e->activeVoices());
        ok = ok && chord == 3 && e->activeVoices() == 0;
        // tempo follows the parameter: 60 BPM halves the rate
        e->setParam(globalAddress(G_Tempo), 60); e->setParam(globalAddress(G_ArpMode), 0);
        e->midi(0x90, 60, 100); e->midi(0x90, 67, 100);
        int starts = 0, prev = 0;
        for (int pos = 0; pos < 96000; pos += 64) { e->render(L.data(), R.data(), 64); const int v = e->activeVoices(); if (v > prev) starts += v - prev; prev = v; }
        std::printf("arp at 60 BPM: %d note starts in 2 s (expect about 8)\n", starts);
        ok = ok && starts >= 6 && starts <= 10;
        delete e;
    }
    {   // vectors: corners isolate a layer; recording 1 bar then looping reproduces the recorded movement
        float lv[2];
        for (int corner = 0; corner < 2; ++corner) {
            Engine* e = new Engine(); e->prepare(48000);
            e->setParam(globalAddress(G_RevOn), 0); e->setParam(layerAddress(1, L_On), 1);
            e->setParam(layerAddress(0, L_On), 0);   // only layer 2 sounds
            e->setParam(globalAddress(G_VecOn), 1);
            e->setParam(globalAddress(G_VecX), corner ? 1.f : 0.f); e->setParam(globalAddress(G_VecY), 0);   // L2 is top-right
            std::vector<float> L(48000), R(48000);
            e->midi(0x90, 60, 100); e->render(L.data(), R.data(), 48000);
            double sum = 0; for (int i = 24000; i < 48000; ++i) sum += L[i] * L[i];
            lv[corner] = (float)std::sqrt(sum / 24000); delete e;
        }
        std::printf("vectors: layer 2 at opposite corner %.4f, at its own corner %.4f\n", lv[0], lv[1]);
        ok = ok && lv[0] < 1e-4f && lv[1] > 0.01f;

        Engine* e = new Engine(); e->prepare(48000);
        e->setParam(globalAddress(G_VecOn), 1);
        e->vectorRecord(1);
        std::vector<float> L(64), R(64);
        // 1 bar at 120 BPM = 2 s; sweep X from 0 to 1 while recording
        for (int pos = 0; pos < 96000; pos += 64) { e->setParam(globalAddress(G_VecX), pos / 96000.f); e->render(L.data(), R.data(), 64); }
        for (int pos = 0; pos < 960; pos += 64) e->render(L.data(), R.data(), 64);
        const int st = e->vectorState();
        e->setParam(globalAddress(G_VecX), 0.f);   // live pad moved away: playback must still follow the recording
        float xs[4];
        for (int q = 0; q < 4; ++q) { for (int pos = 0; pos < 24000; pos += 64) e->render(L.data(), R.data(), 64); xs[q] = e->vectorX(); }
        float path[2048]; double len = 0; const int pts = e->vectorPath(path, 1024, &len);
        std::printf("vector record: state %d, %d points over %.0f beats, playback x %.2f %.2f %.2f %.2f\n", st, pts, len, xs[0], xs[1], xs[2], xs[3]);
        ok = ok && st == 3 && pts == 64 && len == 4.0 && xs[1] > xs[0] && xs[2] > xs[1];
        // save and restore the path into a new engine
        Engine* f = new Engine(); f->prepare(48000); f->setParam(globalAddress(G_VecOn), 1);
        f->setVectorPath(path, pts, len, true);
        float back[2048]; double len2 = 0; const int pts2 = f->vectorPath(back, 1024, &len2);
        f->render(L.data(), R.data(), 64);
        for (int pos = 0; pos < 48000; pos += 64) f->render(L.data(), R.data(), 64);
        std::printf("vector restore: %d points, state %d, x after 1 s %.2f\n", pts2, f->vectorState(), f->vectorX());
        ok = ok && pts2 == 64 && len2 == 4.0 && f->vectorState() == 3 && f->vectorX() > 0.4f && f->vectorX() < 0.6f;
        delete f;
        delete e;
    }

    {   // LFOs: default rates (0.25, 0.5, 2, 6, 1, 3 Hz), tempo sync, hold, sample & hold, custom shape
        Engine* e = new Engine(); e->prepare(48000);
        std::vector<float> L(64), R(64);
        int cross[kNumLfos] = {}; float prev[kNumLfos] = {};
        const int blocks = 8 * 48000 / 64;   // 8 seconds
        for (int b = 0; b < blocks; ++b) {
            e->render(L.data(), R.data(), 64);
            for (int l = 0; l < kNumLfos; ++l) { const float v = e->lfoValue(l); if (b && prev[l] < 0 && v >= 0) ++cross[l]; prev[l] = v; }
        }
        std::printf("lfo cycles in 8 s: %d %d %d %d %d %d (expect 2 4 16 48 8 24)\n", cross[0], cross[1], cross[2], cross[3], cross[4], cross[5]);
        const int expect[kNumLfos] = {2, 4, 16, 48, 8, 24};
        for (int l = 0; l < kNumLfos; ++l) ok = ok && std::abs(cross[l] - expect[l]) <= 1;
        // sync: 1/16 at 120 BPM = 8 Hz
        e->setParam(globalAddress(lfoParam(0, LF_Sync)), 1); e->setParam(globalAddress(lfoParam(0, LF_SyncRate)), 16);
        int c = 0; float pv = 0;
        for (int b = 0; b < 48000 / 64; ++b) { e->render(L.data(), R.data(), 64); const float v = e->lfoValue(0); if (b && pv < 0 && v >= 0) ++c; pv = v; }
        std::printf("lfo sync 1/16 at 120 BPM: %d cycles per second (expect 8)\n", c);
        ok = ok && c >= 7 && c <= 9;
        // hold + retrig: one cycle after a note, then still
        e->setParam(globalAddress(lfoParam(1, LF_Shape)), LS_SawUp); e->setParam(globalAddress(lfoParam(1, LF_Hold)), 1);
        e->setParam(globalAddress(lfoParam(1, LF_Retrig)), 1); e->setParam(globalAddress(lfoParam(1, LF_Rate)), 2);
        e->midi(0x90, 60, 100);
        e->render(L.data(), R.data(), 64);
        const float start = e->lfoValue(1);
        for (int b = 0; b < 48000 / 64; ++b) e->render(L.data(), R.data(), 64);
        const float end1 = e->lfoValue(1);
        for (int b = 0; b < 4800 / 64; ++b) e->render(L.data(), R.data(), 64);
        const float end2 = e->lfoValue(1);
        std::printf("lfo hold: start %.2f, after 1 s %.2f, later %.2f\n", start, end1, end2);
        ok = ok && start < -0.9f && end1 > 0.99f && end2 == end1;
        // sample & hold: steps, few distinct values per cycle
        e->setParam(globalAddress(lfoParam(2, LF_Shape)), LS_SampleHold); e->setParam(globalAddress(lfoParam(2, LF_Rate)), 4);
        int changes = 0; float last = e->lfoValue(2);
        for (int b = 0; b < 48000 / 64; ++b) { e->render(L.data(), R.data(), 64); if (e->lfoValue(2) != last) ++changes; last = e->lfoValue(2); }
        std::printf("lfo sample & hold at 4 Hz: %d steps in 1 s\n", changes);
        ok = ok && changes >= 3 && changes <= 5;
        // custom: a ramp drawn with two nodes, bent by its bezier control point
        const float nodes[6] = {0, -1, 0.6f, 1, 1, 0};
        float table[kLfoTable + 1]; buildLfoTable(nodes, 2, table);
        std::printf("custom table: start %.2f, middle %.2f (bent above 0), end %.2f\n", table[0], table[kLfoTable / 2], table[kLfoTable]);
        ok = ok && table[0] == -1 && table[kLfoTable] == 1 && table[kLfoTable / 2] > 0.1f;
        e->setLfoNodes(3, nodes, 2); e->setParam(globalAddress(lfoParam(3, LF_Shape)), LS_Custom);
        float lo = 2, hi = -2;
        for (int b = 0; b < 48000 / 64; ++b) { e->render(L.data(), R.data(), 64); lo = std::min(lo, e->lfoValue(3)); hi = std::max(hi, e->lfoValue(3)); }
        std::printf("custom lfo range %.2f to %.2f\n", lo, hi);
        ok = ok && lo < -0.95f && hi > 0.95f;
        delete e;
    }
    {   // modulation wire: LFO 4 (6 Hz) on master volume makes the level move; removing it stops that
        float spread[2];
        for (int w = 0; w < 2; ++w) {
            Engine* e = new Engine(); e->prepare(48000);
            e->setParam(globalAddress(G_RevOn), 0); e->setParam(globalAddress(G_VibDepth), 0);
            if (w) e->setWire(0, MS_Lfo4, (int)globalAddress(G_Master), 0.5f);
            e->midi(0x90, 57, 100);
            std::vector<float> L(48000), R(48000); e->render(L.data(), R.data(), 48000);
            float mn = 1e9f, mx = 0;
            for (int k = 24000; k + 1200 <= 48000; k += 1200) { double sum = 0; for (int i = k; i < k + 1200; ++i) sum += L[i] * L[i]; const float r = (float)std::sqrt(sum / 1200); mn = std::min(mn, r); mx = std::max(mx, r); }
            spread[w] = mx / std::max(mn, 1e-6f);
            delete e;
        }
        std::printf("mod wire on master: level swing x%.2f without, x%.2f with\n", spread[0], spread[1]);
        ok = ok && spread[1] > spread[0] * 1.5f;
        Engine* e = new Engine();
        e->setWire(3, MS_ModWheel, (int)layerAddress(0, L_Engine), 1);   // switches cannot be modulated
        int s0, a0; float m0; const bool kept = e->wire(3, s0, a0, m0);
        e->setWire(4, MS_Velocity, (int)layerAddress(1, L_Breath), 0.7f);
        int s1, a1; float m1; e->wire(4, s1, a1, m1);
        std::printf("wire to a switch kept: %d; wire 4: source %d -> %d amount %.1f\n", kept, s1, a1, m1);
        ok = ok && !kept && s1 == MS_Velocity && a1 == (int)layerAddress(1, L_Breath) && m1 == 0.7f;
        delete e;
    }
    {   // MIDI Learn: CC 21 drives L1 Breath; unmapped CC 1 stays the mod wheel
        Engine* e = new Engine(); e->prepare(48000);
        int cc = -1, val = -1;
        const uint32_t c0 = e->lastControlChange(&cc, &val);
        e->midi(0xB0, 21, 64);
        const uint32_t c1 = e->lastControlChange(&cc, &val);
        const float before = e->getParam(layerAddress(0, L_Breath));
        e->setMidiMap(21, (int)layerAddress(0, L_Breath));
        e->midi(0xB3, 21, 127);   // any channel
        const float high = e->getParam(layerAddress(0, L_Breath));
        e->midi(0xB0, 21, 0);
        const float low = e->getParam(layerAddress(0, L_Breath));
        e->setMidiMap(22, (int)globalAddress(G_DlyTime)); e->midi(0xB0, 22, 64);   // logarithmic control: middle is about 141 ms
        const float mid = e->getParam(globalAddress(G_DlyTime));
        e->setMidiMap(21, -1); e->midi(0xB0, 21, 127);
        std::printf("midi learn: counter %u->%u cc %d val %d; breath %.2f, 127 -> %.2f, 0 -> %.2f, unlearned stays %.2f; delay 64 -> %.0f ms\n",
                    c0, c1, cc, val, before, high, low, e->getParam(layerAddress(0, L_Breath)), mid);
        ok = ok && c1 == c0 + 1 && high == 1.f && low == 0.f && e->getParam(layerAddress(0, L_Breath)) == 0.f && mid > 120 && mid < 160;
        delete e;
    }
    {   // master frequency: 432 and 528 (A = 444) scale the pitch
        auto period = [](const std::vector<float>& x) {
            int best = 0; double bestC = -1;
            for (int lag = 60; lag < 400; ++lag) { double c = 0; for (int i = 20000; i < 30000; ++i) c += x[i] * x[i + lag]; if (c > bestC) { bestC = c; best = lag; } }
            // parabolic refinement
            auto C = [&](int lag) { double c = 0; for (int i = 20000; i < 30000; ++i) c += x[i] * x[i + lag]; return c; };
            const double a = C(best - 1), b = C(best), c = C(best + 1);
            return best + 0.5 * (a - c) / (a - 2 * b + c);
        };
        double hz[3];
        for (int t = 0; t < 3; ++t) {
            Engine* e = new Engine(); e->prepare(48000); e->setTuning(t);
            e->setParam(layerAddress(0, L_Human), 0); e->setParam(globalAddress(G_VibDepth), 0); e->setParam(globalAddress(G_RevOn), 0);
            e->setParam(layerAddress(0, L_Engine), E_FOF);
            e->midi(0x90, 57, 100);   // A3, 220 Hz at standard tuning
            std::vector<float> L(48000), R(48000); e->render(L.data(), R.data(), 48000);
            hz[t] = 48000.0 / period(L); delete e;
        }
        std::printf("master frequency: A3 at %.1f / %.1f / %.1f Hz (expect 220 / 216 / 222)\n", hz[0], hz[1], hz[2]);
        ok = ok && std::fabs(hz[0] - 220) < 1.5 && std::fabs(hz[1] - 216) < 1.5 && std::fabs(hz[2] - 222) < 1.5;
    }


    // ---------------- the Singer
    {
        auto clipFor = [](const std::string& lyrics, const std::vector<ClipNote>& notes, int bars, bool loop) {
            ClipSource c; c.name = "t"; c.bars = bars; c.loop = loop; c.lyrics = lyrics; c.notes = notes; return clipToText(c);
        };
        // clip text round trip
        {
            ClipSource c; c.name = "Verse"; c.bars = 2; c.loop = false; c.lyrics = "we are - on-line";
            c.notes = {{0, 1, 60, 0.8f, false, 0}, {1, 0.5f, 62, 0.7f, true, 0.6f}};
            ClipSource d = clipFromText(clipToText(c));
            const bool same = d.name == c.name && d.bars == 2 && !d.loop && d.lyrics == c.lyrics && d.notes.size() == 2 &&
                              d.notes[1].glide && std::fabs(d.notes[1].vibrato - 0.6f) < 1e-3f && d.notes[1].pitch == 62;
            std::printf("clip text round trip: %s\n", same ? "same" : "DIFFERENT");
            ok = ok && same;
            const ClipSource spoken = clipFromText(clipWithSpeech("Talk|4|0|Hello world, are you there?|", 120));
            std::printf("lyrics-only clip gets spoken notes: %zu notes, %d bars\n", spoken.notes.size(), spoken.bars);
            ok = ok && spoken.notes.size() == 6 && spoken.bars >= 1;
        }
        // every voice speaks and sings: finite, audible, not clipping
        const auto speech = speechNotes("Hello world. We are the future, are you ready?", 52, 1.f, false, 120);
        for (int v = 0; v < 12; ++v) {
            Engine* e = new Engine(); e->prepare(48000);
            e->setParam(globalAddress(G_RevOn), 0); e->setParam(globalAddress(G_DlyOn), 0);
            e->setParam(globalAddress(G_SingVoice), (float)v);
            e->setParam(globalAddress(G_SingChoir), v % 3 == 0 ? 0.7f : 0.f);
            e->setParam(globalAddress(G_ClipQuant), CQ_Immediate);
            e->setClipText(0, clipFor("Hello world. We are the future, are you ready?", speech, 4, false));
            e->launchClip(0);
            std::vector<float> L(48000 * 5), R(48000 * 5);
            for (size_t p = 0; p < L.size(); p += 256) e->render(L.data() + p, R.data() + p, (int)std::min<size_t>(256, L.size() - p));
            double sum = 0; float peak = 0; bool fin = true;
            for (size_t i = 0; i < L.size(); ++i) { sum += L[i] * L[i]; peak = std::max(peak, std::fabs(L[i])); fin = fin && std::isfinite(L[i]) && std::isfinite(R[i]); }
            const float rms = (float)std::sqrt(sum / (double)L.size());
            std::printf("singer voice %2d: rms %.3f peak %.3f %s\n", v, rms, peak, fin ? "finite" : "NOT FINITE");
            ok = ok && fin && rms > 0.01f && peak < 1.2f;
            if (v == 0 || v == 3 || v == 9) writeWav("singer_voice" + std::to_string(v) + ".wav", L, R, 48000);
            delete e;
        }
        // pitch: a held "ah" on A3 sings at 220 Hz; formants: "ee" is brighter than "ah"
        {
            float lowHigh[2] = {0, 0}; double hz = 0;
            for (int k = 0; k < 2; ++k) {
                Engine* e = new Engine(); e->prepare(48000);
                e->setParam(globalAddress(G_RevOn), 0); e->setParam(globalAddress(G_DlyOn), 0);
                e->setParam(globalAddress(G_SingVoice), 3); e->setParam(globalAddress(G_SingVibDepth), 0);
                e->setParam(globalAddress(G_SingHuman), 0); e->setParam(globalAddress(G_ClipQuant), CQ_Immediate);
                e->setParam(globalAddress(G_MicModel), 0); e->setParam(globalAddress(G_EqOn), 0);
                e->setClipText(0, clipFor(k == 0 ? "[AA]" : "[IY]", {{0, 3.5f, 57, 0.8f, false, 0}}, 1, false));
                e->launchClip(0);
                std::vector<float> L(48000), R(48000);
                e->render(L.data(), R.data(), 48000);
                // Goertzel energy near 700 Hz (F1 of ah) and 2300 Hz (F2 of ee) over 0.4-0.9 s
                auto band = [&](double f) { double s1 = 0, s2 = 0, c = 2 * std::cos(2 * M_PI * f / 48000);
                    for (int i = 19200; i < 43200; ++i) { const double s0 = L[(size_t)i] + c * s1 - s2; s2 = s1; s1 = s0; }
                    return s1 * s1 + s2 * s2 - c * s1 * s2; };
                double lo = 0, hi = 0;
                for (int h = 1; h * 220 < 4000; ++h) { const double f = h * 220.0, en = band(f); if (f < 1100) lo += en; else if (f > 1900 && f < 2700) hi += en; }
                lowHigh[k] = (float)(10 * std::log10((hi + 1e-12) / (lo + 1e-12)));
                if (k == 0) {
                    auto C = [&](int lag) { double c = 0; for (int i = 20000; i < 30000; ++i) c += L[(size_t)i] * L[(size_t)(i + lag)]; return c; };
                    int best = 0; double bc = -1e30;
                    for (int lag = 120; lag < 400; ++lag) { const double c = C(lag); if (c > bc) { bc = c; best = lag; } }
                    const double a = C(best - 1), b = C(best), c = C(best + 1);
                    hz = 48000.0 / (best + 0.5 * (a - c) / (a - 2 * b + c));
                }
                delete e;
            }
            std::printf("singer pitch A3 %.1f Hz (expect 220); high/low energy: ah %.1f dB, ee %.1f dB\n", hz, lowHigh[0], lowHigh[1]);
            ok = ok && std::fabs(hz - 220) < 2 && lowHigh[1] > lowHigh[0] + 5;
        }
        // launch quantise: at 120 bpm a launch at 0.3 s waits for the next bar (2.0 s) or beat (0.5 s)
        for (int q = 1; q <= 2; ++q) {
            Engine* e = new Engine(); e->prepare(48000);
            e->setParam(globalAddress(G_RevOn), 0); e->setParam(globalAddress(G_DlyOn), 0);
            e->setParam(globalAddress(G_Tempo), 120); e->setParam(globalAddress(G_ClipQuant), (float)q);
            e->setClipText(1, clipFor("[AA]", {{0, 1, 60, 0.9f, false, 0}}, 1, false));
            std::vector<float> L(48000 * 3), R(48000 * 3);
            e->render(L.data(), R.data(), 14400);
            e->launchClip(1);
            const bool queued = true;
            for (size_t p = 14400; p < L.size(); p += 128) {
                e->render(L.data() + p, R.data() + p, (int)std::min<size_t>(128, L.size() - p));
            }
            size_t first = 0;
            for (size_t i = 0; i < L.size(); ++i) if (std::fabs(L[i]) > 1e-3f) { first = i; break; }
            const double t = first / 48000.0, want = q == 1 ? 0.5 : 2.0;
            std::printf("clip launch %s: first sound at %.3f s (expect about %.1f s)\n", q == 1 ? "next beat" : "next bar", t, want);
            ok = ok && queued && t >= want - 0.005 && t < want + 0.06;
            delete e;
        }
        // follow host: the clip lines up with the host's bar 1 and stops when the transport stops
        {
            Engine* e = new Engine(); e->prepare(48000);
            e->setParam(globalAddress(G_RevOn), 0); e->setParam(globalAddress(G_DlyOn), 0);
            e->setParam(globalAddress(G_ClipQuant), CQ_Immediate);
            e->setClipText(2, clipFor("la la la la", {{0, 0.9f, 60, 0.8f, false, 0}, {1, 0.9f, 62, 0.8f, false, 0}, {2, 0.9f, 64, 0.8f, false, 0}, {3, 0.9f, 65, 0.8f, false, 0}}, 1, true));
            const int blk = 480; double beat = 0;   // 480 samples at 120 bpm = 0.02 beats
            std::vector<float> L(blk), R(blk);
            e->setHostTiming(120, 0, true);
            e->launchClip(2);   // host not playing yet: starts as soon as it plays
            float stopped = 0, playing = 0, paused = 0;
            for (int b = 0; b < 50; ++b) { e->render(L.data(), R.data(), blk); for (float x : L) stopped = std::max(stopped, std::fabs(x)); }
            for (int b = 0; b < 150; ++b) { beat += 0.02; e->setHostTiming(120, beat, true); e->render(L.data(), R.data(), blk); for (float x : L) playing = std::max(playing, std::fabs(x)); }
            const float pos = e->clipPosition();
            for (int b = 0; b < 100; ++b) { e->setHostTiming(120, beat, true); e->render(L.data(), R.data(), blk); if (b > 40) for (float x : L) paused = std::max(paused, std::fabs(x)); }
            std::printf("follow host: before play %.4f, playing %.3f (clip at beat %.2f), transport stopped %.5f\n", stopped, playing, pos, paused);
            ok = ok && stopped < 1e-4f && playing > 0.02f && paused < 1e-3f && std::fabs(pos - 3.0f) < 0.1f && e->clipPlaying() == 2;
            delete e;
        }
        // keys sing the lyrics (singer only: the layers stay silent)
        {
            Engine* e = new Engine(); e->prepare(48000);
            e->setParam(globalAddress(G_RevOn), 0); e->setParam(globalAddress(G_DlyOn), 0);
            e->setClipText(0, clipFor("one two three", {}, 1, false));
            e->setParam(globalAddress(G_SingKeys), 1);
            std::vector<float> L(48000), R(48000);
            e->midi(0x90, 60, 100);
            e->render(L.data(), R.data(), 24000);
            e->midi(0x80, 60, 0);
            e->render(L.data() + 24000, R.data() + 24000, 24000);
            float on = 0, tail = 0;
            for (int i = 0; i < 20000; ++i) on = std::max(on, std::fabs(L[(size_t)i]));
            for (int i = 40000; i < 48000; ++i) tail = std::max(tail, std::fabs(L[(size_t)i]));
            std::printf("keys sing: on %.3f, after release %.5f, layer voices %d\n", on, tail, e->activeVoices());
            ok = ok && on > 0.02f && tail < 1e-3f && e->activeVoices() == 0;
            delete e;
        }
    }


    // ---------------- key zones, chords, pro vocoder, per-preset settings
    {
        // key zones: layer 1 below C4, layer 2 from C4 up
        Engine* e = new Engine(); e->prepare(48000);
        e->setParam(globalAddress(G_RevOn), 0); e->setParam(globalAddress(G_DlyOn), 0);
        e->setParam(layerAddress(1, L_On), 1);
        e->setParam(globalAddress(G_ZonesOn), 1);
        e->setParam(layerAddress(0, L_ZoneHi), 59); e->setParam(layerAddress(1, L_ZoneLo), 60);
        e->setParam(layerAddress(1, L_Pan), 1); e->setParam(layerAddress(0, L_Pan), -1);
        e->setParam(layerAddress(0, L_Spread), 0); e->setParam(layerAddress(1, L_Spread), 0);
        std::vector<float> L(24000), R(24000);
        e->midi(0x90, 48, 100); e->render(L.data(), R.data(), 24000);
        double l1 = 0, r1 = 0; for (int i = 12000; i < 24000; ++i) { l1 += L[i] * L[i]; r1 += R[i] * R[i]; }
        e->midi(0x80, 48, 0); e->render(L.data(), R.data(), 24000);
        e->midi(0x90, 72, 100); e->render(L.data(), R.data(), 24000);
        double l2 = 0, r2 = 0; for (int i = 12000; i < 24000; ++i) { l2 += L[i] * L[i]; r2 += R[i] * R[i]; }
        std::printf("key zones: low key L/R %.2f, high key L/R %.2f (expect left, then right)\n", l1 / std::max(r1, 1e-9), l2 / std::max(r2, 1e-9));
        ok = ok && l1 > r1 * 3 && r2 > l2 * 3;
        delete e;
    }
    {
        // the generator: deterministic, fills the length, cadence home at the end
        bool good = true;
        for (int bars : {4, 8, 16, 32, 64, 128}) for (int rh = 0; rh < 4; ++rh) {
            const Progression a = generateProgression(bars, rh, 77), b = generateProgression(bars, rh, 77);
            float end = 0;
            for (const auto& c : a.chords) end = std::max(end, c.start + c.len);
            good = good && progressionToText(a) == progressionToText(b) && std::fabs(end - bars * 4) < 1e-3 && !a.chords.empty()
                   && (a.chords.size() < 3 || a.chords.back().degree == 0) && a.chords.front().degree == 0
                   && progressionToText(progressionFromText(progressionToText(a))) == progressionToText(a);
        }
        const Progression p = generateProgression(8, 1, 5);
        std::string names;
        for (const auto& c : p.chords) names += chordName(c, 9, scaleMask(2), 0.0f) + " ";
        ChordSlot dense; dense.degree = 0;
        std::printf("chord generator: %s; A minor, 8 bars: %s| dense i: %s, IV sus4 9th: %s\n", good ? "deterministic, full length, ends home" : "FAILED",
                    names.c_str(), chordName(dense, 9, scaleMask(2), 1.f).c_str(), chordName(ChordSlot{0, 4, 3, 0, CH_Diatonic, 2, 3, 0, 0}, 0, scaleMask(1), 0).c_str());
        ok = ok && good;
        // voicing moves smoothly: the upper voices of I -> IV -> V -> I move little
        int prev[8], pn = 0, moves = 0;
        for (int d : {0, 3, 4, 0}) {
            ChordSlot c; c.degree = d; int out[8];
            const int n = voiceChord(c, 0, scaleMask(1), 0.f, 0, false, prev, pn, out);
            if (pn) for (int j = 0; j < n; ++j) { int m = 99; for (int q = 0; q < pn; ++q) m = std::min(m, std::abs(out[j] - prev[q])); moves += m; }
            pn = n; for (int j = 0; j < n; ++j) prev[j] = out[j];
        }
        std::printf("voice leading I-IV-V-I: %d semitones of movement in total (expect 12 or fewer)\n", moves);
        ok = ok && moves <= 12;
    }
    {
        // the chord player: plays at 120 BPM, a new chord every bar, notes through the layers
        Engine* e = new Engine(); e->prepare(48000);
        e->setParam(globalAddress(G_RevOn), 0); e->setParam(globalAddress(G_DlyOn), 0);
        e->setParam(globalAddress(G_ClipQuant), 0); e->setParam(globalAddress(G_ChordHuman), 0);
        e->setParam(layerAddress(0, L_Release), 20);
        e->setChordText(progressionToText(generateProgression(4, 1, 9)));
        e->playChords();
        std::vector<float> L(48000 * 8), R(48000 * 8);
        int maxVoices = 0; std::vector<int> idx;
        for (size_t p = 0; p < L.size(); p += 480) {
            e->render(L.data() + p, R.data() + p, 480);
            maxVoices = std::max(maxVoices, e->activeVoices());
            if (p % 48000 == 24000) idx.push_back(e->currentChord());
        }
        bool fin = true; float pk = 0; for (float x : L) { fin = fin && std::isfinite(x); pk = std::max(pk, std::fabs(x)); }
        std::printf("chord player: chords at each half bar %d %d %d %d %d %d %d %d, up to %d voices, peak %.2f\n",
                    idx[0], idx[1], idx[2], idx[3], idx[4], idx[5], idx[6], idx[7], maxVoices, pk);
        ok = ok && fin && idx[0] == 0 && idx[2] == 1 && idx[4] == 2 && idx[6] == 3 && maxVoices >= 4 && pk > 0.05f;
        e->stopChords();
        e->render(L.data(), R.data(), 48000);
        e->render(L.data(), R.data(), 48000);
        float tail = 0; for (int i = 0; i < 48000; ++i) tail = std::max(tail, std::fabs(L[(size_t)i]));
        std::printf("chords stopped: tail %.5f, voices %d\n", tail, e->activeVoices());
        ok = ok && tail < 1e-3f;
        delete e;
    }
    {
        // pro vocoder: every carrier, freeze, sibilance and shift stay finite and sound
        bool good = true;
        for (int car = 0; car < 5; ++car) {
            Engine* e = new Engine(); e->prepare(48000);
            e->setParam(layerAddress(0, L_Engine), E_Vocoder); e->setParam(layerAddress(0, L_VocCarrier), (float)car);
            e->setParam(layerAddress(0, L_VocBands), 5); e->setParam(layerAddress(0, L_VocSib), 0.8f);
            e->setParam(layerAddress(0, L_VocShift), 5); e->setParam(layerAddress(0, L_VocEmph), 0.7f);
            e->setParam(layerAddress(0, L_VocFreeze), car == 3 ? 1.f : 0.f); e->setParam(layerAddress(0, L_VocRelease), 300);
            std::vector<float> L(48000), R(48000);
            e->midi(0x90, 52, 100); e->render(L.data(), R.data(), 48000);
            double s = 0; bool fin = true; for (float x : L) { s += x * x; fin = fin && std::isfinite(x); }
            const double rms = std::sqrt(s / 48000);
            std::printf("vocoder carrier %d: rms %.3f %s\n", car, rms, fin ? "finite" : "NOT FINITE");
            good = good && fin && rms > 0.01;
            delete e;
        }
        ok = ok && good;
    }
    {
        // tuning and polyphony are parameters (saved with presets)
        Engine* e = new Engine();
        e->setTuning(1); e->setPolyphony(3);
        const bool good = e->getParam(globalAddress(G_Tuning)) == 1.f && e->getParam(globalAddress(G_Polyphony)) == 3.f && e->polyphony() == 3;
        std::printf("tuning and polyphony as parameters: %s\n", good ? "yes" : "NO");
        ok = ok && good;
        delete e;
    }

    // silence after release: the engine must return to zero
    {
        Engine* e = new Engine();
        e->prepare(48000);
        e->setParam(globalAddress(G_RevOn), 0);
        std::vector<float> L(48000 * 12), R(48000 * 12);
        e->midi(0x90, 60, 100);
        e->render(L.data(), R.data(), 48000);
        e->midi(0x80, 60, 0);
        e->render(L.data() + 48000, R.data() + 48000, 48000 * 11);
        float tail = 0;
        for (size_t i = 48000 * 11; i < L.size(); ++i) tail = std::max(tail, std::fabs(L[i]));
        std::printf("tail after release      %g, active voices %d\n", tail, e->activeVoices());
        ok = ok && tail < 1e-4f && e->activeVoices() == 0;
        float spec[64];
        e->getSpectrum(spec, 64);
        delete e;
    }
    std::printf(ok ? "ALL CHECKS PASSED\n" : "CHECKS FAILED\n");
    return ok ? 0 : 1;
}
