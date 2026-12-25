#!/usr/bin/env python3
"""Synthetic swipes of English, Romanian and mixed text on one QWERTY keyboard, for swipe-eval
(README.md).

Uses android/benchmark/typing/swipe_paths.py's finger model, the one both Hex keyboards are
scored with, on the typing gate's held-out Tatoeba sentences. Writes one <set>.tsv a set:
set, sentence, position, word, language (en|ro), the word before, points (x,y,t: key pitches
from the keys' top left, seconds), and the text before as the keyboard would have it.

Sets:
  en, ro                       the held-out sentences as they are
  en.en, ro.ro, en.ro, ro.en   two sentences with a full stop between them
  en>ro, ro>en                 one sentence then one of the other language, as one line of text
  en+ro, ro+en                 a sentence with one word of the other language put in

usage: sets.py --out DIR [--limit 1200] [--noise typical|neat|sloppy] [--seed 1] [--sets a,b]
"""
import argparse, gzip, math, os, sys

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))
sys.path.insert(0, os.path.join(REPO, "android/benchmark/typing"))
import swipe_paths as sp  # noqa: E402

sp.ROWS.setdefault("ro", sp.ROWS["en"])


def sentences(lang):
    path = os.path.join(REPO, "android/benchmark/typing/held-out", f"{lang}.tsv.gz")
    with gzip.open(path, "rt", encoding="utf-8") as src:
        return [[w for w in line.rstrip("\n").split("\t")[2].lower().split(" ") if w] for line in src]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--noise", default="typical", choices=sorted(sp.NOISE))
    ap.add_argument("--limit", type=int, default=1200)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--sets", default="en,ro,en>ro,ro>en,ro+en,en+ro,en.en,ro.ro,en.ro,ro.en")
    ap.add_argument("--out", required=True, help="directory: one <set>.tsv each")
    a = ap.parse_args()
    noise = {**sp.NOISE[a.noise], "rate": 120.0, "flow": 0.0, "hesitate": 0.0}
    layout = sp.Layout("en")
    text = {"en": sentences("en")[: a.limit], "ro": sentences("ro")[: a.limit]}
    os.makedirs(a.out, exist_ok=True)
    out = None

    def clean(word):
        return word.strip(".,!?;:\"()[]{}„”“«»…")

    def emit(name, n, words, rng):
        """words: [(word, lang)]; a word "." ends a sentence. The eighth column is the text before
        the word, as the keyboard would see it once every word before went in right."""
        sloppiness = math.exp(rng.gaussian() * noise["sloppiness"])
        previous, before = "", ""
        for position, (raw, lang) in enumerate(words):
            if raw == ".":
                before = before.rstrip(" ") + ". "
                previous = ""
                continue
            w = clean(raw)
            if not w:
                continue
            seq = layout.key_sequence(w) if all(c.isalpha() or c == "'" for c in w) else None
            if seq is not None and len(seq) >= 2:
                pts, ts = sp.swipe_timed([layout.centres[c] for c in seq], noise, sloppiness, rng, layout.on_letter)
                out.write(f"{name}\t{n}\t{position}\t{w}\t{lang}\t{previous}\t{sp.points_text(layout, pts, ts)}\t{before}\n")
            previous = w if seq is not None else ""
            before += w + " "

    for index, name in enumerate(a.sets.split(",")):
        if out:
            out.close()
        out = open(os.path.join(a.out, name + ".tsv"), "w", encoding="utf-8")
        rng = sp.SplitMix64((a.seed * 7919 + 101 * (index + 1)) & sp.MASK)
        pick = sp.SplitMix64((a.seed * 104729 + index) & sp.MASK)
        if name in ("en", "ro"):
            for n, s in enumerate(text[name]):
                emit(name, n, [(w, name) for w in s], rng)
        elif name in ("en>ro", "ro>en"):
            first, second = name.split(">")
            for n, s in enumerate(text[first]):
                other = text[second][(n * 7 + 3) % len(text[second])]
                emit(name, n, [(w, first) for w in s] + [(w, second) for w in other], rng)
        elif "." in name:
            first, second = name.split(".")
            for n, s in enumerate(text[first]):
                other = text[second][(n * 11 + 5) % len(text[second])]
                emit(name, n, [(w, first) for w in s] + [(".", first)] + [(w, second) for w in other], rng)
        elif name in ("ro+en", "en+ro"):
            host, guest = name.split("+")
            # A guest word a speaker would borrow: four letters or more.
            pool = [w for s in text[guest] for w in s if len(clean(w)) >= 4 and clean(w).isalpha()]
            for n, s in enumerate(text[host]):
                if len(s) < 3:
                    continue
                at = 1 + int(pick.unit() * (len(s) - 1))
                word = pool[int(pick.unit() * len(pool))]
                emit(name, n, [(w, host) for w in s[:at]] + [(word, guest)] + [(w, host) for w in s[at:]], rng)


if __name__ == "__main__":
    main()
