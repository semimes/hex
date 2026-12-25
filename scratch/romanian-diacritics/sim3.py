"""A Python port of RomanianDiacritics.scores/choice as on this branch (sentence start and end,
the forms' lines), reading a shipped-format list. Used to cross-check the Swift chooser and to
score lists offline.  sim3.py LIST SENTENCES... [--no-start] [--end] [--errors N]"""
import collections, gzip, json, math, re, sys

FOLD = str.maketrans('ăâîșț', 'aaist')
MARGIN, WEIGHT, FORM_WEIGHT, FORM_SHARE = 0.5, 2.0, 10.0, 0.05


def load(path):
    table = {}
    for line in open(path, encoding='utf-8'):
        plain, _, text = line.rstrip('\n').partition('\t')
        table[plain] = text
    return table


CACHE = {}


def parse(table, plain):
    if plain not in CACHE:
        head, *contexts = table[plain].split('|')
        parts = head.split(' ')
        family = [(parts[0], 1.0)] if len(parts) == 1 else [(parts[i], float(parts[i + 1])) for i in range(0, len(parts), 2)]
        ctx = {}
        for c in contexts:
            p = c.split(' ')
            ctx[p[0]] = [(family[int(p[i])][0], float(p[i + 1])) for i in range(1, len(p) - 1, 2)]
        sides = [None] * len(family)
        names = [s for s, _ in family]
        for i, (s, n) in enumerate(family):
            if len(s) >= 4 and s.endswith('a') and s[:-1] + 'ă' in names:
                j = names.index(s[:-1] + 'ă'); m = family[j][1]
                if min(n, m) >= FORM_SHARE * (n + m):
                    sides[i], sides[j] = 0, 1
        CACHE[plain] = (family, ctx, sides)
    return CACHE[plain]


def form_odds(table, mark, word):
    base, here = table.get('-a'), table.get('-a' + mark + word)
    if not base or not here:
        return None
    a, b = map(float, base.split(' ')); x, y = map(float, here.split(' '))
    if a <= 0 or b <= 0:
        return None
    sa, sb = a / (a + b), b / (a + b)
    return ((x + FORM_WEIGHT * sa) / (x + y + FORM_WEIGHT) / sa, (y + FORM_WEIGHT * sb) / (x + y + FORM_WEIGHT) / sb)


def scores(table, plain, previous, nxt):
    if plain not in table or plain.startswith('-'):
        return []
    family, ctx, sides = parse(table, plain)
    total = sum(n for _, n in family)
    shares = [(n + 0.5) / (total + 0.5 * len(family)) for _, n in family]
    out = [math.log(p) for p in shares]
    for mark, word in (('<', previous), ('>', nxt)):
        c = ctx.get(mark + word, []) if word else []
        expected = shares
        odds = form_odds(table, mark, word) if word and any(s is not None for s in sides) else None
        if odds:
            moved = [p * (odds[s] if s is not None else 1) for p, s in zip(shares, sides)]
            expected = [x / sum(moved) for x in moved]
        elif not c:
            continue
        seen = sum(n for _, n in c)
        here = dict(c)
        for i, (spelling, _) in enumerate(family):
            out[i] += math.log((here.get(spelling, 0) + WEIGHT * expected[i]) / (seen + WEIGHT) / shares[i])
    return [(s, x) for (s, _), x in zip(family, out)]


def choice(table, plain, previous, nxt, margin=MARGIN):
    scored = scores(table, plain, previous, nxt)
    if not scored:
        return plain
    best = max(scored, key=lambda s: s[1])
    mine = dict(scored).get(plain)
    if mine is None:
        return best[0]
    return best[0] if best[1] - mine >= margin else plain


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


def cases(path, start=True, end=False):
    """(plain, previous, next, wanted, sentence) for each word the sims type."""
    for words in sentences(path):
        folded = [w.lower().translate(FOLD) for w in words]
        for i, w in enumerate(words):
            if (i and w[0].isupper()) or len(w) < 2:
                continue  # a name's capital mid-sentence is left to ro.spellings
            yield (folded[i], folded[i - 1] if i else ('^' if start else None),
                   folded[i + 1] if i + 1 < len(words) else ('$' if end else None), w.lower(), words)


def evaluate(table, path, start=True, end=False, both=True, margin=MARGIN):
    """both=False: as space decides, from the word before alone (and the end, if `end`)."""
    stats = collections.Counter(); errors = []; bad = set()
    for n, (plain, previous, nxt, want, words) in enumerate(cases(path, start, end)):
        if not both and nxt != '$':
            nxt = None
        got = choice(table, plain, previous, nxt, margin)
        marked = want != plain
        stats['words'] += 1; stats['marked' if marked else 'plain'] += 1
        if got != want:
            kind = ('missed' if got == plain else 'wrong mark') if marked else 'added'
            stats[kind] += 1; errors.append((kind, want, got, ' '.join(words))); bad.add(id(words))
    stats['wrong'] = stats['missed'] + stats['wrong mark'] + stats['added']
    return stats, errors


def report(stats):
    w = stats['words']
    return (f"{stats['wrong']:4d} wrong of {w} ({100 * stats['wrong'] / w:.2f}%): missed {stats['missed']:3d}, wrong mark {stats['wrong mark']:3d} "
            f"of {stats['marked']} marked; added {stats['added']:3d} of {stats['plain']} plain ({100 * stats['added'] / w:.2f}% of words)")


if __name__ == '__main__':
    args = sys.argv[1:]
    show = int(args[args.index('--errors') + 1]) if '--errors' in args else 0
    table = load(args[0])
    for path in [a for a in args[1:] if not a.startswith('--') and not a.isdigit()]:
        stats, errors = evaluate(table, path, start='--no-start' not in args, end='--end' in args)
        print(f"{path.split('/')[-1]:14s}", report(stats))
        for e in errors[:show]:
            print('   ', *e, sep=' | ')
