#!/usr/bin/env python3
"""Scores swipe-eval's readings (README.md): how often the word meant came first, and how often
it was typed or in the strip (among the first four), per set and per language of the word.

usage: score.py <dir of .jsonl> [--from N] [--to N] [--misses N]

Columns: "before" is origin/dev's mix, "weight" and "spelling" each fix alone, "after" both, and
"alone" the word's own language's decoder with no second language (Romanian's with its
spellings), which the mix can't be expected to beat. --misses prints N words each way that
"after" got wrong where "before" was right, and the reverse.
"""
import argparse, collections, glob, json, os

FOLD = str.maketrans("ăâîșşțţ", "aaisstt")
ORDER = ["en", "ro", "en.en", "ro.ro", "en.ro", "ro.en", "en>ro", "ro>en", "en+ro", "ro+en"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dir")
    ap.add_argument("--from", dest="first", type=int, default=0)
    ap.add_argument("--to", type=int, default=10**9)
    ap.add_argument("--misses", type=int, default=0)
    a = ap.parse_args()

    stats = collections.defaultdict(collections.Counter)
    lost, won = [], []
    for path in sorted(glob.glob(os.path.join(a.dir, "*.jsonl"))):
        with open(path, encoding="utf-8") as f:
            for line in f:
                d = json.loads(line)
                if not a.first <= d["s"] < a.to:
                    continue
                target, lang = d["word"], d["lang"]
                read = {k: [w.lower() for w in d[k]] for k in ("ship", "weight", "spell", "fixed")}
                read["alone"] = [w.lower() for w in (d["roSpelled"] if lang == "ro" else d["en"])]
                keys = [(d["set"], lang), ("every set", lang)]
                if d["stop"]:
                    keys.append(("after a full stop", lang))
                for key in keys:
                    s = stats[key]
                    s["n"] += 1
                    for name, words in read.items():
                        s[name + "1"] += words[:1] == [target]
                        s[name + "4"] += target in words
                    first = read["fixed"][0] if read["fixed"] else ""
                    if first != target and first.translate(FOLD) == target.translate(FOLD):
                        s["marks"] += 1
                before, after = read["ship"][:1] == [target], read["fixed"][:1] == [target]
                if before != after:
                    (won if after else lost).append(
                        f"{d['set']:6} after \"{d['prev']}\" [{target}]: {d['ship'][:3]} -> {d['fixed'][:3]}"
                    )

    def rank(key):
        name = key[0]
        return (ORDER.index(name) if name in ORDER else len(ORDER) + (name != "every set"), key[1])

    print("set                lang  swipes | first word right: before weight spelling  after  alone | in four: before  after | other marks")
    for key in sorted(stats, key=rank):
        s = stats[key]
        n = s["n"]

        def pct(name):
            return f"{100 * s[name] / n:6.1f}"

        print(f"{key[0]:18} {key[1]:4} {n:7d} |                   {pct('ship1')} {pct('weight1')}   {pct('spell1')} {pct('fixed1')} {pct('alone1')} |"
              f"          {pct('ship4')} {pct('fixed4')} | {pct('marks')}")
    if a.misses:
        print(f"\nright before, wrong after: {len(lost)}")
        print("\n".join("  " + x for x in lost[:a.misses]))
        print(f"\nwrong before, right after: {len(won)}")
        print("\n".join("  " + x for x in won[:a.misses]))


if __name__ == "__main__":
    main()
