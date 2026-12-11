#!/usr/bin/env python3
"""Copies the lyric dictionary and spelling rules from DSP/VVLyrics.hpp into src/dsp.js, so both engines pronounce alike."""
import re, json, os
here = os.path.dirname(os.path.abspath(__file__))
def run():
    cpp = open(os.path.join(here, '..', 'DSP', 'VVLyrics.hpp')).read()
    dsec = cpp[cpp.index('lyricDictionary('):cpp.index('lyricRules()')]
    words = re.findall(r'\{"([^"]+)",\s*"([^"]+)"\}', dsec)
    rsec = cpp[cpp.index('lyricRules()'):cpp.index('namespace lyricsdetail')]
    rules = re.findall(r'"([^"]*\|[^"]*\|[^"]*\|[^"]*)"', rsec)
    block = '/*LYRIC_DATA_BEGIN*/\n// generated from DSP/VVLyrics.hpp by gen_lyrics.py\nconst LYRIC_DICT = ' + json.dumps(words) + ';\nconst LYRIC_RULES = ' + json.dumps(rules) + ';\n/*LYRIC_DATA_END*/'
    p = os.path.join(here, 'src', 'dsp.js')
    js = open(p).read()
    js2 = re.sub(r'/\*LYRIC_DATA_BEGIN\*/.*?/\*LYRIC_DATA_END\*/', lambda m: block, js, flags=re.S)
    if js2 != js: open(p, 'w').write(js2)
    return len(words), len(rules)
if __name__ == '__main__':
    print('lyric data: %d words, %d rules' % run())
