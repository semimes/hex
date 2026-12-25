"""Offline check of Romanian diacritics choice: a Python port of RomanianDiacritics.scores/choice
(AutocorrectEngine+RomanianDiacritics.swift), run over reference sentences typed without marks.
Usage: sim.py LIST SENTENCES [--errors N]   (SENTENCES: ro.tsv.gz held-out, .jsonl dev, or .txt)"""
import gzip, json, math, re, sys, collections

FOLD = str.maketrans('ăâîșț', 'aaist')
MARGIN, WEIGHT = 0.5, 2.0


def load(path):
    table = {}
    for line in open(path, encoding='utf-8'):
        plain, _, text = line.rstrip('\n').partition('\t')
        table[plain] = text
    return table


def parse(text):
    head, *contexts = text.split('|')
    parts = head.split(' ')
    family = [(parts[0], 1.0)] if len(parts) == 1 else [(parts[i], float(parts[i + 1])) for i in range(0, len(parts), 2)]
    ctx = {}
    for c in contexts:
        p = c.split(' ')
        ctx[p[0]] = [(family[int(p[i])][0], float(p[i + 1])) for i in range(1, len(p) - 1, 2)]
    return family, ctx


CACHE = {}


def scores(table, plain, previous, nxt):
    if plain not in table:
        return []
    if plain not in CACHE:
        CACHE[plain] = parse(table[plain])
    family, ctx = CACHE[plain]
    total = sum(n for _, n in family)
    out = []
    for spelling, n in family:
        prior = (n + 0.5) / (total + 0.5 * len(family))
        score = math.log(prior)
        for key in (('<' + previous) if previous else None, ('>' + nxt) if nxt else None):
            c = ctx.get(key) if key else None
            if c:
                seen = sum(x for _, x in c)
                here = dict(c).get(spelling, 0)
                score += math.log((here + WEIGHT * prior) / (seen + WEIGHT) / prior)
        out.append((spelling, score))
    return out


def choice(table, plain, previous, nxt):
    scored = scores(table, plain, previous, nxt)
    if not scored:
        return plain
    best = max(scored, key=lambda s: s[1])
    mine = dict(scored).get(plain)
    if mine is None:
        return best[0]
    return best[0] if best[1] - mine >= MARGIN else plain


def sentences(path):
    if path.endswith('.tsv.gz'):
        for line in gzip.open(path, 'rt', encoding='utf-8'):
            yield line.split('\t')[2].split()
    elif path.endswith('.jsonl'):
        for line in open(path, encoding='utf-8'):
            yield json.loads(line)['intended'].split()
    else:
        for line in open(path, encoding='utf-8'):
            ws = re.findall(r'[A-Za-zăâîșțĂÂÎȘȚ]+', line)
            if ws:
                yield ws


def evaluate(table, path, chooser=choice, show=0):
    stats = collections.Counter()
    errors = []
    for words in sentences(path):
        folded = [w.lower().translate(FOLD) for w in words]
        ok = True
        for i, w in enumerate(words):
            if i and w[0].isupper():
                continue  # a name's capital mid-sentence is left to ro.spellings
            want = w.lower()
            if len(want) < 2:
                continue
            got = chooser(table, folded[i], folded[i - 1] if i else None, folded[i + 1] if i + 1 < len(words) else None)
            marked = want != folded[i]
            stats['words'] += 1
            stats['marked' if marked else 'plain'] += 1
            if got == want:
                stats['right'] += 1
                continue
            ok = False
            kind = ('missed' if got == folded[i] else 'wrong mark') if marked else 'added'
            stats[kind] += 1
            errors.append((kind, want, got, ' '.join(words)))
        stats['sentences'] += 1
        stats['sentences right'] += ok
    return stats, errors


def report(stats):
    w = stats['words']
    bad = stats['missed'] + stats['wrong mark'] + stats['added']
    return (f"{bad} wrong of {w} ({100 * bad / w:.2f}%): missed {stats['missed']}, wrong mark {stats['wrong mark']} "
            f"of {stats['marked']} marked; added {stats['added']} of {stats['plain']} plain; "
            f"sentences right {stats['sentences right']}/{stats['sentences']}")


if __name__ == '__main__':
    table = load(sys.argv[1])
    show = int(sys.argv[sys.argv.index('--errors') + 1]) if '--errors' in sys.argv else 0
    for path in [a for a in sys.argv[2:] if not a.startswith('--') and not a.isdigit()]:
        stats, errors = evaluate(table, path)
        print(path.split('/')[-1], report(stats))
        for e in errors[:show]:
            print('   ', *e, sep=' | ')
