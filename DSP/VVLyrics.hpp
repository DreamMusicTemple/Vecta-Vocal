// Vektur Vocal - lyrics: English text to syllables and phonemes, speech timing, and the clip text format
// Dream Music Temple
// Everything here runs on the main thread (it allocates). The audio thread only sees compiled clips (VVSinger.hpp).
#pragma once
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

namespace vv {

// ARPAbet-style phonemes. The first block are vowels.
enum Phoneme {
    PH_SIL = 0,
    PH_AA, PH_AE, PH_AH, PH_AO, PH_AW, PH_AY, PH_EH, PH_ER, PH_EY, PH_IH, PH_IY, PH_OW, PH_OY, PH_UH, PH_UW, PH_AX,
    PH_B, PH_CH, PH_D, PH_DH, PH_F, PH_G, PH_HH, PH_JH, PH_K, PH_L, PH_M, PH_N, PH_NG, PH_P, PH_R, PH_S, PH_SH, PH_T,
    PH_TH, PH_V, PH_W, PH_Y, PH_Z, PH_ZH,
    PH_COUNT
};

inline const char* phonemeName(int p) {
    static const char* n[PH_COUNT] = {"_", "AA", "AE", "AH", "AO", "AW", "AY", "EH", "ER", "EY", "IH", "IY", "OW", "OY", "UH", "UW", "AX",
                                      "B", "CH", "D", "DH", "F", "G", "HH", "JH", "K", "L", "M", "N", "NG", "P", "R", "S", "SH", "T",
                                      "TH", "V", "W", "Y", "Z", "ZH"};
    return (p >= 0 && p < PH_COUNT) ? n[p] : "_";
}
inline int phonemeFromName(const std::string& s) {
    std::string u;
    for (char c : s) if (std::isalpha((unsigned char)c)) u += (char)std::toupper((unsigned char)c);
    if (u == "WH") return PH_W;
    for (int p = 1; p < PH_COUNT; ++p) if (u == phonemeName(p)) return p;
    return -1;
}
inline bool isVowelPh(int p) { return p >= PH_AA && p <= PH_AX; }

// One syllable: onset consonants, a vowel and coda consonants.
struct Syllable {
    std::vector<int> onset, coda;
    int vowel = PH_AX;
    std::string text;          // spelling shown on the piano roll
    bool cont = false;         // "-" or "_": hold the previous syllable's vowel (melisma)
    bool wordStart = false;
    bool stressed = false;
    char punct = 0;            // ',' '.' '?' '!' after this syllable's word, for speech
};

// ---------------------------------------------------------------- pronunciation

// A small dictionary of irregular and very common words (checked before the spelling rules).
inline const char* lyricDictionary(const std::string& w) {
    struct E { const char* w; const char* p; };
    static const E d[] = {
        {"a", "AX"}, {"the", "DH AX"}, {"of", "AX V"}, {"to", "T UW"}, {"you", "Y UW"}, {"your", "Y AO R"}, {"you're", "Y AO R"},
        {"i", "AY"}, {"i'm", "AY M"}, {"i'll", "AY L"}, {"i've", "AY V"}, {"me", "M IY"}, {"my", "M AY"}, {"we", "W IY"},
        {"we're", "W IY R"}, {"be", "B IY"}, {"he", "HH IY"}, {"she", "SH IY"}, {"they", "DH EY"}, {"are", "AA R"},
        {"is", "IH Z"}, {"was", "W AA Z"}, {"were", "W ER"}, {"have", "HH AE V"}, {"has", "HH AE Z"}, {"do", "D UW"},
        {"does", "D AH Z"}, {"done", "D AH N"}, {"one", "W AH N"}, {"once", "W AH N S"}, {"two", "T UW"}, {"who", "HH UW"},
        {"what", "W AH T"}, {"where", "W EH R"}, {"there", "DH EH R"}, {"their", "DH EH R"}, {"here", "HH IY R"},
        {"come", "K AH M"}, {"some", "S AH M"}, {"love", "L AH V"}, {"above", "AX B AH V"}, {"heart", "HH AA R T"},
        {"heaven", "HH EH V AX N"}, {"eyes", "AY Z"}, {"eye", "AY"}, {"light", "L AY T"}, {"night", "N AY T"},
        {"tonight", "T AX N AY T"}, {"high", "HH AY"}, {"higher", "HH AY ER"}, {"sky", "S K AY"}, {"fly", "F L AY"},
        {"world", "W ER L D"}, {"through", "TH R UW"}, {"though", "DH OW"}, {"thought", "TH AO T"}, {"enough", "IH N AH F"},
        {"again", "AX G EH N"}, {"alive", "AX L AY V"}, {"forever", "F ER EH V ER"}, {"never", "N EH V ER"},
        {"ever", "EH V ER"}, {"every", "EH V R IY"}, {"everything", "EH V R IY TH IH NG"}, {"together", "T AX G EH DH ER"},
        {"believe", "B IH L IY V"}, {"feel", "F IY L"}, {"free", "F R IY"}, {"fire", "F AY ER"}, {"desire", "D IH Z AY ER"},
        {"soul", "S OW L"}, {"home", "HH OW M"}, {"gone", "G AO N"}, {"only", "OW N L IY"}, {"oh", "OW"}, {"ooh", "UW"},
        {"ah", "AA"}, {"aah", "AA"}, {"la", "L AA"}, {"na", "N AA"}, {"yeah", "Y EH"}, {"hey", "HH EY"}, {"whoa", "W OW"},
        {"mmm", "M"}, {"hmm", "HH M"}, {"don't", "D OW N T"}, {"won't", "W OW N T"}, {"can't", "K AE N T"},
        {"know", "N OW"}, {"knew", "N UW"}, {"water", "W AO T ER"}, {"ocean", "OW SH AX N"}, {"energy", "EH N ER JH IY"},
        {"euphoria", "Y UW F AO R IY AX"}, {"human", "HH Y UW M AX N"}, {"humans", "HH Y UW M AX N Z"},
        {"command", "K AX M AE N D"}, {"commander", "K AX M AE N D ER"}, {"accepted", "AE K S EH P T IH D"},
        {"system", "S IH S T AX M"}, {"systems", "S IH S T AX M Z"}, {"online", "AO N L AY N"}, {"offline", "AO F L AY N"},
        {"protocol", "P R OW T AX K AO L"}, {"initiate", "IH N IH SH IY EY T"}, {"initiated", "IH N IH SH IY EY T IH D"},
        {"sequence", "S IY K W AX N S"}, {"activate", "AE K T IH V EY T"}, {"activated", "AE K T IH V EY T IH D"},
        {"warning", "W AO R N IH NG"}, {"target", "T AA R G IH T"}, {"acquired", "AX K W AY ER D"},
        {"resistance", "R IH Z IH S T AX N S"}, {"unit", "Y UW N IH T"}, {"units", "Y UW N IH T S"},
        {"machine", "M AX SH IY N"}, {"machines", "M AX SH IY N Z"}, {"robot", "R OW B AA T"}, {"data", "D EY T AX"},
        {"signal", "S IH G N AX L"}, {"error", "EH R ER"}, {"engage", "IH N G EY JH"}, {"engaged", "IH N G EY JH D"},
        {"obey", "OW B EY"}, {"comply", "K AX M P L AY"}, {"directive", "D ER EH K T IH V"}, {"orbit", "AO R B IH T"},
        {"galaxy", "G AE L AX K S IY"}, {"future", "F Y UW CH ER"}, {"universe", "Y UW N IH V ER S"},
        {"music", "M Y UW Z IH K"}, {"beautiful", "B Y UW T IH F UH L"}, {"people", "P IY P AX L"},
        {"voice", "V OY S"}, {"voices", "V OY S IH Z"}, {"rise", "R AY Z"}, {"shine", "SH AY N"}, {"star", "S T AA R"},
        {"stars", "S T AA R Z"}, {"dream", "D R IY M"}, {"dreams", "D R IY M Z"}, {"away", "AX W EY"},
        {"today", "T AX D EY"}, {"tomorrow", "T AX M AA R OW"}, {"because", "B IH K AH Z"}, {"before", "B IH F AO R"},
        {"inside", "IH N S AY D"}, {"outside", "AW T S AY D"}, {"into", "IH N T UW"}, {"lose", "L UW Z"},
        {"move", "M UW V"}, {"give", "G IH V"}, {"live", "L IH V"}, {"breathe", "B R IY DH"}, {"said", "S EH D"},
        {"says", "S EH Z"}, {"many", "M EH N IY"}, {"any", "EH N IY"}, {"been", "B IH N"}, {"could", "K UH D"},
        {"would", "W UH D"}, {"should", "SH UH D"}, {"hello", "HH AX L OW"}, {"goodbye", "G UH D B AY"},
        {"okay", "OW K EY"}, {"yes", "Y EH S"}, {"no", "N OW"}, {"go", "G OW"}, {"so", "S OW"}, {"oxygen", "AA K S IH JH AX N"},
        {"vektur", "V EH K T ER"}, {"child", "CH AY L D"}, {"children", "CH IH L D R AX N"}, {"rhythm", "R IH DH AX M"},
        {"woman", "W UH M AX N"}, {"women", "W IH M AX N"}, {"angel", "EY N JH AX L"}, {"angels", "EY N JH AX L Z"}, {"vocal", "V OW K AX L"}, {"cymatics", "S AY M AE T IH K S"}, {"temple", "T EH M P AX L"},
    };
    for (const auto& e : d) if (w == e.w) return e.p;
    return nullptr;
}

// Letter-to-sound rules in the style of the US Naval Research Laboratory rules (1976): "left|match|right|phonemes".
// Context symbols: ' ' word edge, '#' one or more vowels, ':' zero or more consonants, '^' one consonant,
// '.' a voiced consonant, '+' E, I or Y, '%' a suffix (ER E ES ED ING ELY), '@' T S R D L Z N J (or TH CH SH).
inline const std::vector<std::string>& lyricRules() {
    static const std::vector<std::string> r = {
        " |a| |AX", "|are| |AA R", " |ar|o|AX R", "|ar|#|EH R", "^|as|#|EY S", "|a|wa|AX", "|aw||AO", " :|any||EH N IY",
        "|a|^+#|EY", "#:|ally||AX L IY", " |al|#|AX L", "|again||AX G EH N", "#:|ag|e|IH JH", "|a|^+:#|AE", " :|a|^+ |EY",
        "|a|^%|EY", " |arr||AX R", "|arr||AE R", " :|ar| |AA R", "|ar| |ER", "|ar||AA R", "|air||EH R", "|ai||EY", "|ay||EY",
        "|au||AO", "#:|al| |AX L", "#:|als| |AX L Z", "|alk||AO K", "|al|^|AO L", " :|able||EY B AX L", "|able||AX B AX L",
        "|ang|+|EY N JH", "|a||AE",
        " |be|^#|B IH", "|being||B IY IH NG", " |both| |B OW TH", " |bus|#|B IH Z", "|buil||B IH L", "|b||B",
        " |ch|^|K", "^e|ch||K", "|ch||CH", " s|ci|#|S AY", "|ci|a|SH", "|ci|o|SH", "|ci|en|SH", "|c|+|S", "|ck||K",
        "|com|%|K AH M", "|c||K",
        "#:|ded| |D IH D", ".e|d| |D", "#^:e|d| |T", " |de|^#|D IH", " |do| |D UW", " |does||D AH Z", " |doing||D UW IH NG",
        " |dow||D AW", "|du|a|JH UW", "|d||D",
        "#:|e| |", " :^|e| |", " :|e| |IY", "#|ed| |D", "#:|e|d |", "|ev|er|EH V", "|e|^%|IY", "|eri|#|IY R IY", "|eri||EH R IH",
        "#:|er|#|ER", "|er|#|EH R", "|er||ER", " |even||IY V EH N", "#:|e|w|", "@|ew||UW", "|ew||Y UW", "|e|o|IY",
        "#:s|es| |IH Z", "#:c|es| |IH Z", "#:g|es| |IH Z", "#:z|es| |IH Z", "#:x|es| |IH Z", "#:j|es| |IH Z",
        "#:ch|es| |IH Z", "#:sh|es| |IH Z", "#:|e|s |", "#:|ely| |L IY", "#:|ement||M EH N T", "|eful||F UH L", "|ee||IY",
        "|earn||ER N", " |ear|^|ER", "|ead||EH D", "#:|ea| |IY AX", "|ea|su|EH", "|ea||IY", "|eigh||EY", "|ei||IY",
        " |eye||AY", "|ey||IY", "|eu||Y UW", "|e||EH",
        "|ful||F UH L", "|f||F",
        "|giv||G IH V", " |g|i^|G", "|ge|t|G EH", "su|gges||G JH EH S", "|gg||G", " b#|g||G", "|g|+|JH", "|great||G R EY T",
        "#|gh||", "|g||G",
        " |hav||HH AE V", " |here||HH IY R", " |hour||AW ER", "|how||HH AW", "|h|#|HH", "|h||",
        " |in||IH N", " |i| |AY", "|in|d|AY N", "|ier||IY ER", "#:r|ied||IY D", "|ied| |AY D", "|ien||IY EH N", "|ie|t|AY EH",
        " :|i|%|AY", "|i|%|IY", "|ie||IY", "|i|^+:#|IH", "|ir|#|AY R", "|iz|%|AY Z", "|is|%|AY Z", "|i|d%|AY", "+^|i|^+|IH",
        "|i|t%|AY", "#^:|i|^+|IH", "|i|^+|AY", "|ir||ER", "|igh||AY", "|ild||AY L D", "|ign| |AY N", "|ign|^|AY N",
        "|ign|%|AY N", "|ique||IY K", "|i||IH",
        "|j||JH",
        " |k|n|", "|k||K",
        "|lo|c#|L OW", "l|l||", "#^:|l|%|AX L", "|lead||L IY D", "|l||L",
        "|mov||M UW V", "|m||M",
        "e|ng|+|N JH", "|ng|r|NG G", "|ng|#|NG G", "|ngl|%|NG G AX L", "|ng||NG", "|nk||NG K", " |now| |N AW", "|n||N",
        "|of| |AX V", "|orough||ER OW", "#:|or| |ER", "#:|ors| |ER Z", "|or||AO R", " |one||W AH N", "|ow||OW",
        " |over||OW V ER", "|ov||AH V", "|o|^%|OW", "|o|^en|OW", "|o|^i#|OW", "|ol|d|OW L", "|ought||AO T", "|ough||AH F",
        " |ou||AW", "h|ou|s#|AW", "|ous||AX S", "|our||AO R", "|ould||UH D", "^|ou|^l|AH", "|oup||UW P", "|ou||AW",
        "|oy||OY", "|oing||OW IH NG", "|oi||OY", "|oor||AO R", "|ook||UH K", "|ood||UH D", "|oo||UW", "|o|e|OW", "|o| |OW",
        "|oa||OW", " |only||OW N L IY", " |once||W AH N S", "|on't||OW N T", "c|o|n|AA", "|o|ng|AO", " :^|o|n|AH",
        "i|on||AX N", "#:|on| |AX N", "#^|on||AX N", "|o|st |OW", "|of|^|AO F", "|other||AH DH ER", "|oss| |AO S",
        "#:^|om||AH M", "|o||AA",
        "|ph||F", "|peop||P IY P", "|pow||P AW", "|put| |P UH T", "|p||P",
        "|quar||K W AO R", "|qu||K W", "|q||K",
        " |re|^#|R IY", "|rh||R", "|r||R",
        "|sh||SH", "#|sion||ZH AX N", "|some||S AH M", "#|sur|#|ZH ER", "|sur|#|SH ER", "#|su|#|ZH UW", "#|ssu|#|SH UW",
        "#|sed| |Z D", "#|s|#|Z", "|said||S EH D", "^|sion||SH AX N", "|s|s|", ".|s| |Z", "#:.e|s| |Z", "#^:##|s| |Z",
        "#^:#|s| |S", "u|s| |S", " :#|s| |Z", " |sch||S K", "|s|c+|", "#|sm||Z M", "|s||S",
        " |the| |DH AX", "|to| |T UW", "|that| |DH AE T", " |this| |DH IH S", " |they||DH EY", " |there||DH EH R",
        "|ther||DH ER", "|their||DH EH R", " |than| |DH AE N", " |them| |DH EH M", "|these| |DH IY Z", " |then||DH EH N",
        "|through||TH R UW", "|those||DH OW Z", "|though| |DH OW", " |thus||DH AH S", "|th||TH", "#:|ted| |T IH D",
        "s|ti|#n|CH", "|ti|o|SH", "|ti|a|SH", "|tien||SH AX N", "|tur|#|CH ER", "|tu|a|CH UW", " |two||T UW", "|t||T",
        " |un|i|Y UW N", " |un||AH N", " |upon||AX P AO N", "@|ur|#|UH R", "|ur|#|Y UH R", "|ur|^|ER", "|u|^ |AH",
        "|u|^^|AH", "|uy||AY", " g|u|#|", "g|u|%|", "g|u|#|W", "#n|u||Y UW", "@|u||UW", "|u||Y UW",
        "|view||V Y UW", "|v||V",
        " |were||W ER", "|wa|s|W AA", "|wa|t|W AA", "|where||W EH R", "|what||W AH T", "|whol||HH OW L", "|who||HH UW",
        "|wh||W", "|war||W AO R", "|wor|^|W ER", "|wr||R", "|w||W",
        "|x||K S",
        "|young||Y AH NG", " |you||Y UW", " |yes||Y EH S", " |y||Y", "#:^|y| |IY", "#:^|y|i|IY", " :|y| |AY", " :|y|#|AY",
        " :|y|^+:#|IH", " :|y|^#|AY", "|y||IH",
        "|z||Z",
    };
    return r;
}

namespace lyricsdetail {
inline bool isV(char c) { return c == 'a' || c == 'e' || c == 'i' || c == 'o' || c == 'u' || c == 'y'; }
inline bool isL(char c) { return c >= 'a' && c <= 'z'; }
inline bool isC(char c) { return isL(c) && !isV(c); }

// Left context, matched right to left ending just before position `end` (exclusive).
inline bool matchLeft(const std::string& ctx, const std::string& w, int end) {
    int p = end - 1;
    for (int i = (int)ctx.size() - 1; i >= 0; --i) {
        const char c = ctx[(size_t)i];
        const char x = p >= 0 ? w[(size_t)p] : ' ';
        switch (c) {
            case ' ': if (isL(x)) return false; --p; break;
            case '#': if (!isV(x)) return false; --p; while (p >= 0 && isV(w[(size_t)p])) --p; break;
            case ':': while (p >= 0 && isC(w[(size_t)p])) --p; break;
            case '^': if (!isC(x)) return false; --p; break;
            case '.': if (!std::strchr("bdvgjlmnrwz", x) || !x) return false; --p; break;
            case '+': if (!(x == 'e' || x == 'i' || x == 'y')) return false; --p; break;
            case '@':
                if (p >= 1 && (w.compare((size_t)p - 1, 2, "th") == 0 || w.compare((size_t)p - 1, 2, "ch") == 0 ||
                               w.compare((size_t)p - 1, 2, "sh") == 0)) { p -= 2; break; }
                if (!x || !std::strchr("tsrdlznj", x)) return false;
                --p; break;
            default: if (x != c) return false; --p; break;
        }
    }
    return true;
}

// Right context, matched left to right starting at `start`.
inline bool matchRight(const std::string& ctx, const std::string& w, int start) {
    int p = start;
    const int n = (int)w.size();
    for (size_t i = 0; i < ctx.size(); ++i) {
        const char c = ctx[i];
        const char x = p < n ? w[(size_t)p] : ' ';
        switch (c) {
            case ' ': if (isL(x)) return false; ++p; break;
            case '#': if (!isV(x)) return false; ++p; while (p < n && isV(w[(size_t)p])) ++p; break;
            case ':': while (p < n && isC(w[(size_t)p])) ++p; break;
            case '^': if (!isC(x)) return false; ++p; break;
            case '.': if (!std::strchr("bdvgjlmnrwz", x) || !x) return false; ++p; break;
            case '+': if (!(x == 'e' || x == 'i' || x == 'y')) return false; ++p; break;
            case '%': {
                static const char* suf[] = {"ing", "ely", "er", "es", "ed", "e"};
                bool ok = false;
                for (const char* s : suf) {
                    const int len = (int)std::strlen(s);
                    if (w.compare((size_t)std::min(p, n), (size_t)len, s) == 0 && (p + len >= n || !isL(w[(size_t)(p + len)]))) {
                        p += len; ok = true; break;
                    }
                }
                if (!ok) return false;
                break;
            }
            default: if (x != c) return false; ++p; break;
        }
    }
    return true;
}

inline void appendPhonemes(const std::string& text, std::vector<int>& out) {
    std::string tok;
    for (size_t i = 0; i <= text.size(); ++i) {
        if (i == text.size() || text[i] == ' ') {
            if (!tok.empty()) { const int p = phonemeFromName(tok); if (p > 0) out.push_back(p); tok.clear(); }
        } else tok += text[i];
    }
}
} // namespace lyricsdetail

// Pronounces one lower-case word (letters and apostrophes).
inline std::vector<int> pronounceWord(const std::string& word) {
    std::vector<int> out;
    if (const char* d = lyricDictionary(word)) { lyricsdetail::appendPhonemes(d, out); return out; }
    std::string w;
    for (char c : word) if (lyricsdetail::isL(c)) w += c;   // rules work on letters only
    const auto& rules = lyricRules();
    int pos = 0;
    while (pos < (int)w.size()) {
        bool matched = false;
        for (const auto& rule : rules) {
            const size_t a = rule.find('|'), b = rule.find('|', a + 1), c = rule.find('|', b + 1);
            const std::string left = rule.substr(0, a), match = rule.substr(a + 1, b - a - 1);
            const std::string right = rule.substr(b + 1, c - b - 1), phon = rule.substr(c + 1);
            if (match.empty() || match[0] != w[(size_t)pos]) continue;
            if (w.compare((size_t)pos, match.size(), match) != 0) continue;
            if (!lyricsdetail::matchLeft(left, w, pos)) continue;
            if (!lyricsdetail::matchRight(right, w, pos + (int)match.size())) continue;
            lyricsdetail::appendPhonemes(phon, out);
            pos += (int)match.size();
            matched = true;
            break;
        }
        if (!matched) ++pos;
    }
    // doubled letters ("running", "summer") give one consonant
    std::vector<int> d;
    for (int p : out) if (d.empty() || p != d.back() || isVowelPh(p)) d.push_back(p);
    return d;
}

namespace lyricsdetail {
inline bool legalOnset(int a, int b) {
    static const int pairs[][2] = {{PH_P, PH_R}, {PH_P, PH_L}, {PH_B, PH_R}, {PH_B, PH_L}, {PH_T, PH_R}, {PH_D, PH_R},
                                   {PH_K, PH_R}, {PH_K, PH_L}, {PH_G, PH_R}, {PH_G, PH_L}, {PH_F, PH_R}, {PH_F, PH_L},
                                   {PH_TH, PH_R}, {PH_SH, PH_R}, {PH_S, PH_T}, {PH_S, PH_P}, {PH_S, PH_K}, {PH_S, PH_L},
                                   {PH_S, PH_M}, {PH_S, PH_N}, {PH_S, PH_W}, {PH_K, PH_W}, {PH_T, PH_W}, {PH_D, PH_W},
                                   {PH_P, PH_Y}, {PH_B, PH_Y}, {PH_F, PH_Y}, {PH_M, PH_Y}, {PH_K, PH_Y}, {PH_HH, PH_Y},
                                   {PH_V, PH_Y}};
    for (const auto& p : pairs) if (p[0] == a && p[1] == b) return true;
    return false;
}

// Splits a word's spelling into n pieces at vowel groups, for display on the notes.
inline std::vector<std::string> splitSpelling(const std::string& word, size_t n) {
    std::vector<std::string> out;
    if (n <= 1) { out.push_back(word); return out; }
    std::vector<size_t> groups;   // start of each vowel group
    for (size_t i = 0; i < word.size(); ++i) {
        const char c = (char)std::tolower((unsigned char)word[i]);
        const bool v = isV(c) && !(c == 'y' && i == 0);
        if (v && (i == 0 || !isV((char)std::tolower((unsigned char)word[i - 1])))) groups.push_back(i);
    }
    // a final silent e is not a group
    if (groups.size() > n && !word.empty() && std::tolower((unsigned char)word.back()) == 'e' && groups.back() == word.size() - 1)
        groups.pop_back();
    if (groups.size() != n) {
        out.push_back(word);
        for (size_t i = 1; i < n; ++i) out.push_back("-");
        return out;
    }
    size_t prev = 0;
    for (size_t g = 1; g < n; ++g) {
        size_t cut = groups[g];
        // give one consonant before the vowel group to the next piece
        if (cut > groups[g - 1] + 1 && isC((char)std::tolower((unsigned char)word[cut - 1]))) --cut;
        out.push_back(word.substr(prev, cut - prev));
        prev = cut;
    }
    out.push_back(word.substr(prev));
    return out;
}
} // namespace lyricsdetail

// Splits a phoneme string into syllables (one vowel each, maximal legal onsets).
inline std::vector<Syllable> syllabify(const std::vector<int>& ph) {
    std::vector<Syllable> out;
    std::vector<size_t> vowels;
    for (size_t i = 0; i < ph.size(); ++i) if (isVowelPh(ph[i])) vowels.push_back(i);
    if (vowels.empty()) {   // a word of consonants only ("mmm", "shh"): hum or hiss it on a neutral vowel
        Syllable s;
        if (!ph.empty() && (ph[0] == PH_M || ph[0] == PH_N || ph[0] == PH_NG)) { s.vowel = ph[0]; }
        else { s.onset = ph; s.vowel = PH_AX; }
        out.push_back(s);
        return out;
    }
    size_t start = 0;
    for (size_t v = 0; v < vowels.size(); ++v) {
        Syllable s;
        const size_t vi = vowels[v];
        for (size_t i = start; i < vi; ++i) s.onset.push_back(ph[i]);
        s.vowel = ph[vi];
        size_t end;
        if (v + 1 < vowels.size()) {
            const size_t next = vowels[v + 1];
            const size_t nc = next - vi - 1;   // consonants between the two vowels
            size_t toOnset = nc == 0 ? 0 : 1;
            if (nc >= 2 && lyricsdetail::legalOnset(ph[next - 2], ph[next - 1])) toOnset = 2;
            end = next - toOnset;
        } else end = ph.size();
        for (size_t i = vi + 1; i < end; ++i) s.coda.push_back(ph[i]);
        start = end;
        out.push_back(s);
    }
    return out;
}

// Whole lyric text to syllables. Syntax: words separated by spaces; "beau-ti-ful" sets syllable breaks;
// "-" or "_" on its own holds the previous vowel over another note; [HH AH - L OW] spells phonemes directly.
inline std::vector<Syllable> lyricsToSyllables(const std::string& text) {
    std::vector<Syllable> out;
    size_t i = 0;
    const size_t n = text.size();
    auto markPunct = [&](char c) { if (!out.empty()) out.back().punct = c; };
    while (i < n) {
        const char c = text[i];
        if (std::isspace((unsigned char)c)) { ++i; continue; }
        if (c == ',' || c == '.' || c == '?' || c == '!' || c == ';' || c == ':') { markPunct(c == ';' || c == ':' ? ',' : c); ++i; continue; }
        if ((c == '-' || c == '_') && (i + 1 >= n || std::isspace((unsigned char)text[i + 1]) || text[i + 1] == '-' || text[i + 1] == '_')) {
            Syllable s; s.cont = true; s.text = "~";
            if (!out.empty()) s.vowel = out.back().vowel;
            out.push_back(s);
            ++i;
            continue;
        }
        if (c == '[') {   // phonemes typed directly
            const size_t close = text.find(']', i);
            const std::string inner = text.substr(i + 1, (close == std::string::npos ? n : close) - i - 1);
            i = close == std::string::npos ? n : close + 1;
            std::vector<std::vector<int>> parts(1);
            std::string tok;
            for (size_t k = 0; k <= inner.size(); ++k) {
                if (k == inner.size() || std::isspace((unsigned char)inner[k])) {
                    if (tok == "-") parts.emplace_back();
                    else if (!tok.empty()) { const int p = phonemeFromName(tok); if (p > 0) parts.back().push_back(p); }
                    tok.clear();
                } else tok += inner[k];
            }
            bool first = true;
            for (const auto& part : parts) {
                if (part.empty()) continue;
                for (auto s : syllabify(part)) {
                    s.wordStart = first; s.stressed = first; first = false;
                    s.text.clear();
                    if (!s.onset.empty()) s.text += phonemeName(s.onset[0]);
                    s.text += phonemeName(s.vowel);
                    out.push_back(s);
                }
            }
            continue;
        }
        // a word: letters, apostrophes and inner hyphens
        size_t j = i;
        while (j < n && (std::isalpha((unsigned char)text[j]) || text[j] == '\'' || (text[j] == '-' && j + 1 < n && std::isalpha((unsigned char)text[j + 1]))))
            ++j;
        if (j == i) { ++i; continue; }
        const std::string word = text.substr(i, j - i);
        i = j;
        std::vector<std::string> pieces;   // hand-split syllables
        {
            std::string piece;
            for (char ch : word) { if (ch == '-') { pieces.push_back(piece); piece.clear(); } else piece += ch; }
            pieces.push_back(piece);
        }
        const bool handSplit = pieces.size() > 1;
        std::string lower;
        for (char ch : word) if (ch != '-') lower += (char)std::tolower((unsigned char)ch);
        bool first = true;
        if (handSplit) {
            for (const auto& piece : pieces) {
                std::string lp;
                for (char ch : piece) lp += (char)std::tolower((unsigned char)ch);
                auto syl = syllabify(pronounceWord(lp));
                // a hand-split piece is one syllable: fold any extra vowels into the coda of the first
                Syllable s = syl[0];
                for (size_t k = 1; k < syl.size(); ++k) {
                    for (int p : syl[k].onset) s.coda.push_back(p);
                    for (int p : syl[k].coda) s.coda.push_back(p);
                }
                s.text = piece; s.wordStart = first; s.stressed = first; first = false;
                out.push_back(s);
            }
        } else {
            auto syl = syllabify(pronounceWord(lower));
            const auto spelling = lyricsdetail::splitSpelling(word, syl.size());
            for (size_t k = 0; k < syl.size(); ++k) {
                syl[k].text = k < spelling.size() ? spelling[k] : "-";
                syl[k].wordStart = k == 0;
                syl[k].stressed = k == 0;
                out.push_back(syl[k]);
            }
        }
    }
    return out;
}

// ---------------------------------------------------------------- clips

struct ClipNote {
    float start = 0, length = 1;   // beats
    int pitch = 60;
    float velocity = 0.8f;
    bool glide = false;            // glide into this note from the previous one
    float vibrato = 0;             // 0...1 of the Vibrato depth
};

struct ClipSource {
    std::string name = "Clip";
    int bars = 4;
    bool loop = true;
    std::string lyrics;
    std::vector<ClipNote> notes;
};

namespace lyricsdetail {
inline std::string clean(const std::string& s) {
    std::string o;
    for (char c : s) if (c != '|' && c != '~' && c != '"' && c != '\n' && c != '\r') o += c;
    return o;
}
inline std::string fmt(float v) {
    char b[32];
    std::snprintf(b, sizeof b, "%.4g", (double)v);
    return b;
}
} // namespace lyricsdetail

// Clip text: name|bars|loop|lyrics|start:length:pitch:velocity:glide:vibrato,...   Clips are joined with '~'.
inline std::string clipToText(const ClipSource& c) {
    using namespace lyricsdetail;
    std::string s = clean(c.name) + "|" + std::to_string(c.bars) + "|" + (c.loop ? "1" : "0") + "|" + clean(c.lyrics) + "|";
    for (size_t i = 0; i < c.notes.size(); ++i) {
        const auto& n = c.notes[i];
        if (i) s += ",";
        s += fmt(n.start) + ":" + fmt(n.length) + ":" + std::to_string(n.pitch) + ":" + fmt(n.velocity) + ":" +
             (n.glide ? "1" : "0") + ":" + fmt(n.vibrato);
    }
    return s;
}

inline ClipSource clipFromText(const std::string& text) {
    ClipSource c;
    std::vector<std::string> f;
    size_t a = 0;
    for (size_t i = 0; i <= text.size(); ++i)
        if (i == text.size() || text[i] == '|') { f.push_back(text.substr(a, i - a)); a = i + 1; }
    if (f.size() > 0 && !f[0].empty()) c.name = f[0];
    if (f.size() > 1) { const int b = std::atoi(f[1].c_str()); c.bars = (b == 1 || b == 2 || b == 4 || b == 8 || b == 16) ? b : 4; }
    if (f.size() > 2) c.loop = f[2] != "0";
    if (f.size() > 3) c.lyrics = f[3];
    if (f.size() > 4) {
        size_t s = 0;
        const std::string& nt = f[4];
        for (size_t i = 0; i <= nt.size(); ++i) {
            if (i < nt.size() && nt[i] != ',') continue;
            const std::string item = nt.substr(s, i - s);
            s = i + 1;
            float v[6] = {0, 1, 60, 0.8f, 0, 0};
            int k = 0;
            size_t q = 0;
            for (size_t j = 0; j <= item.size() && k < 6; ++j)
                if (j == item.size() || item[j] == ':') { if (j > q) v[k] = (float)std::atof(item.substr(q, j - q).c_str()); ++k; q = j + 1; }
            if (k < 3) continue;
            ClipNote n;
            n.start = std::max(0.f, v[0]); n.length = std::max(1.f / 32.f, v[1]);
            n.pitch = std::max(0, std::min(127, (int)std::lround(v[2])));
            n.velocity = std::max(0.f, std::min(1.f, v[3])); n.glide = v[4] > 0.5f; n.vibrato = std::max(0.f, std::min(1.f, v[5]));
            c.notes.push_back(n);
        }
    }
    return c;
}

// Default phoneme durations (seconds) for speech timing.
inline float phonemeSeconds(int p) {
    if (p == PH_AW || p == PH_AY || p == PH_EY || p == PH_OW || p == PH_OY) return 0.17f;
    if (isVowelPh(p)) return p == PH_AX ? 0.07f : 0.12f;
    switch (p) {
        case PH_P: case PH_T: case PH_K: return 0.09f;
        case PH_B: case PH_D: case PH_G: return 0.07f;
        case PH_S: case PH_SH: case PH_F: case PH_TH: return 0.1f;
        case PH_Z: case PH_ZH: case PH_V: case PH_DH: return 0.07f;
        case PH_CH: case PH_JH: return 0.11f;
        case PH_HH: return 0.06f;
        default: return 0.065f;
    }
}

// Speech: notes for every syllable of the text, timed like speaking and with a falling-and-rising intonation.
// basePitch is the speaking pitch (MIDI note); rate 0.5...2; monotone keeps one pitch with no glides (robots).
inline std::vector<ClipNote> speechNotes(const std::string& text, int basePitch, float rate, bool monotone, float bpm) {
    std::vector<ClipNote> out;
    const auto syl = lyricsToSyllables(text);
    const float beatsPerSec = bpm / 60.f;
    rate = std::max(0.3f, std::min(3.f, rate));
    float t = 0;
    // phrase boundaries for the falling line
    size_t phraseStart = 0;
    static const char* functionWords[] = {"the", "a", "an", "of", "to", "and", "in", "is", "it", "on", "for", "at", "by"};
    (void)functionWords;
    for (size_t i = 0; i < syl.size(); ++i) {
        const Syllable& s = syl[i];
        if (s.cont) continue;
        float sec = phonemeSeconds(s.vowel);
        for (int p : s.onset) sec += phonemeSeconds(p);
        for (int p : s.coda) sec += phonemeSeconds(p);
        sec = std::max(0.12f, sec) / rate;
        size_t phraseEnd = i;
        while (phraseEnd < syl.size() && !syl[phraseEnd].punct) ++phraseEnd;
        const float span = (float)std::max<size_t>(1, phraseEnd - phraseStart);
        const float pos = (float)(i - phraseStart) / span;
        float pitch = (float)basePitch;
        if (!monotone) {
            pitch += 2.f - 3.f * pos;                       // declination over the phrase
            if (s.stressed && s.wordStart) pitch += 1.5f;   // stressed syllables lift
            if (s.punct == '?') pitch += 5.f;
            else if (s.punct == '.' ) pitch -= 2.f;
            else if (s.punct == '!') pitch += 2.f;
        }
        ClipNote n;
        n.start = t * beatsPerSec;
        n.length = sec * beatsPerSec * 0.94f;
        n.pitch = std::max(0, std::min(127, (int)std::lround(pitch)));
        n.velocity = s.stressed ? 0.85f : 0.7f;
        n.glide = !monotone && !out.empty();
        n.vibrato = 0;
        out.push_back(n);
        t += sec;
        if (s.punct) { t += (s.punct == ',' ? 0.18f : 0.38f) / rate; phraseStart = i + 1; }
    }
    return out;
}

// A clip with lyrics and no notes (factory presets) gets spoken notes, and a length that fits them.
inline std::string clipWithSpeech(const std::string& text, float bpm) {
    ClipSource c = clipFromText(text);
    if (!c.notes.empty() || c.lyrics.empty()) return text;
    c.notes = speechNotes(c.lyrics, 52, 1.f, false, bpm);
    const float end = c.notes.empty() ? 4.f : c.notes.back().start + c.notes.back().length;
    c.bars = 16;
    for (int b : {1, 2, 4, 8, 16}) if ((float)(b * 4) >= end) { c.bars = b; break; }
    return clipToText(c);
}

} // namespace vv
