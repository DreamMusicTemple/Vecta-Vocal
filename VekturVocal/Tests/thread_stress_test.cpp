// Vektur Vocal - concurrency stress test for the engine's thread-safety rules.
// One thread renders audio (and plays host MIDI directly, as the render block does) while an "interface" thread
// and a "MIDI input" thread call everything the app calls from the main queue and from CoreMIDI.
// Build with ThreadSanitizer to check for data races:
//   c++ -std=c++17 -O1 -g -fsanitize=thread -I../DSP thread_stress_test.cpp ../DSP/VVEngine.cpp ../DSP/VVParams.cpp -o thread_stress_test
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <random>
#include <thread>
#include <vector>
#include "VVEngine.hpp"

using namespace vv;

int main(int argc, char** argv) {
    const double seconds = argc > 1 ? std::atof(argv[1]) : 4.0;
    Engine* e = new Engine();
    e->prepare(48000);

    std::atomic<bool> stop{false};
    std::atomic<long> blocks{0}, uiCalls{0}, midiCalls{0};
    std::atomic<bool> bad{false};

    // ---- audio thread
    std::thread audio([&] {
        std::vector<float> L(256), R(256), in(256);
        std::mt19937 rng(1);
        long n = 0;
        while (!stop.load()) {
            for (int i = 0; i < 256; ++i) in[(size_t)i] = 0.2f * std::sin(0.03f * (float)(n * 256 + i));
            if ((n & 15) == 0) e->midi(0x90, (uint8_t)(48 + rng() % 24), 100);      // host events
            if ((n & 15) == 8) e->midi(0x80, (uint8_t)(48 + rng() % 24), 0);
            if ((n & 63) == 3) e->midi(0xB0, 1, (uint8_t)(rng() % 128));
            e->render(L.data(), R.data(), 256, in.data(), in.data());
            for (int i = 0; i < 256; ++i) if (!std::isfinite(L[(size_t)i]) || !std::isfinite(R[(size_t)i])) bad = true;
            ++n;
        }
        blocks = n;
    });

    // ---- MIDI input thread (CoreMIDI)
    std::thread midi([&] {
        std::mt19937 rng(2);
        long n = 0;
        while (!stop.load()) {
            const uint8_t note = (uint8_t)(36 + rng() % 48);
            e->pushMidi(0x90, note, (uint8_t)(1 + rng() % 127));
            e->pushMidi(0x80, note, 0);
            e->pushMidi(0xE0, 0, (uint8_t)(rng() % 128));
            n += 3;
            std::this_thread::sleep_for(std::chrono::microseconds(200));
        }
        midiCalls = n;
    });

    // ---- interface thread (main queue)
    std::thread ui([&] {
        std::mt19937 rng(3);
        std::uniform_real_distribution<float> u(0.f, 1.f);
        const char* clips[] = {
            "Hello|2|1|hello world sing with me|0:1:60:100:0:0,1:1:62:100:0:0,2:1:64:100:0:0,3:1:65:100:0:0",
            "Ooh|1|1|ooh|0:2:57:90:0.2:0.3,2:2:60:90:0:0",
            "",
        };
        std::vector<float> xy, spec(64), freqs(32, 1000.f), eq(32);
        long n = 0;
        while (!stop.load()) {
            const int k = (int)(rng() % 22);
            switch (k) {
            case 0: case 1: case 2: {   // knobs: any parameter, any value (the engine clamps)
                const bool global = rng() % 3 == 0;
                const uint32_t a = global ? globalAddress((int)(rng() % G_Count)) : layerAddress((int)(rng() % kNumLayers), (int)(rng() % L_Count));
                e->setParam(a, -2.f + 6.f * u(rng));
                break;
            }
            case 3: e->pushMidi(0x90, (uint8_t)(48 + rng() % 24), 90); break;      // on-screen keys
            case 4: e->pushMidi(0x80, (uint8_t)(48 + rng() % 24), 0); break;
            case 5: e->setClipText((int)(rng() % 8), clips[rng() % 3]); break;
            case 6: e->launchClip((int)(rng() % 8)); break;
            case 7: e->stopClips(); break;
            case 8: e->setChordText("8|" + std::to_string(rng() % 1000) + "|"); break;
            case 9: (rng() % 2) ? e->playChords() : e->stopChords(); break;
            case 10: { int order[] = {3, 1, 0, 2, 5, 4}; e->setChainOrder(order, 6); break; }
            case 11: e->setWire((int)(rng() % 64), (int)(rng() % 8), (int)layerAddress(0, (int)(rng() % L_Count)), u(rng) - 0.5f); break;
            case 12: { float nodes[] = {0, 0, 0, 0.5f, 1, 0.3f, 1, 0, 0}; e->setLfoNodes((int)(rng() % 6), nodes, 3); break; }
            case 13: e->setFace(u(rng), u(rng), u(rng), u(rng), u(rng) * 2 - 1, rng() % 2); break;
            case 14: { int v[] = {0, 1, 2, 3, 4}; e->setVowelSequence(v, 5); break; }
            case 15: {
                const int pts = 64;
                xy.assign(2 * pts + 2, 0.f);
                for (int i = 0; i < 2 * pts; ++i) xy[(size_t)i] = u(rng);
                e->setVectorPath(xy.data(), pts, 4.0, rng() % 2);
                break;
            }
            case 16: { const int c = (int)(rng() % 4); if (c == 0) e->vectorRecord(1); else if (c == 1) e->vectorStop(); else if (c == 2) e->vectorPlay(); else e->vectorClear(); break; }
            case 17: { std::vector<float> out(2 * VectorRecorder::kMaxPoints); double len = 0; e->vectorPath(out.data(), VectorRecorder::kMaxPoints, &len); break; }
            case 18: e->getSpectrum(spec.data(), 64); break;
            case 19: e->eqResponse(freqs.data(), eq.data(), 32); break;
            case 20: (void)e->activeVoices(); (void)e->peakL(); (void)e->lfoValue(0); (void)e->vectorX(); (void)e->clipPosition(); (void)e->currentChord(); break;
            case 21: e->setQuality((int)(rng() % 4)); break;
            }
            ++n;
            if ((n & 7) == 0) std::this_thread::sleep_for(std::chrono::microseconds(100));
        }
        uiCalls = n;
    });

    std::this_thread::sleep_for(std::chrono::duration<double>(seconds));
    stop = true;
    audio.join(); midi.join(); ui.join();
    std::printf("rendered %ld blocks, %ld interface calls, %ld MIDI messages, output %s\n",
                blocks.load(), uiCalls.load(), midiCalls.load(), bad ? "NOT FINITE" : "finite");
    delete e;
    return bad ? 1 : 0;
}
