"""Experiments: a model merged from per-source count pickles (rocount.py ctx), scored offline.
Import and drive from a notebook-style script; see exp*.py."""
import collections, gzip, json, math, pickle, re

FOLD = str.maketrans('ăâîșț', 'aaist')
KINDS = {'left': '<', 'right': '>', 'left2': '<<', 'right2': '>>'}


class Model:
    def __init__(self, sources, max_families=60000, min_share=0.02, class_least=0.05):
        """sources: [(pickle path, weight)]."""
        seen = collections.Counter()
        raw = {k: collections.Counter() for k in KINDS}
        self.klass = collections.Counter()
        self.joint = collections.Counter()
        self.stats = {}
        for path, weight in sources:
            d = pickle.load(open(path, 'rb'))
            self.stats[path] = d['stats']
            for s, n in d['seen'].items():
                seen[s] += weight * n
            for k in KINDS:
                t = raw[k]
                for key, n in d[k].items():
                    t[key] += weight * n
            for key, n in d['class'].items():
                self.klass[key] += weight * n
            for key, n in d['joint'].items():
                self.joint[key] += weight * n
            del d
        spellings = collections.defaultdict(dict)
        for w, n in seen.items():
            if n >= 2:
                spellings[w.translate(FOLD)][w] = n
        families = [(p, c) for p, c in spellings.items() if any(s != p for s in c)]
        families.sort(key=lambda pc: -sum(pc[1].values()))
        families = families[:max_families]
        self.fam = {p: sorted(c.items(), key=lambda sn: -sn[1]) for p, c in families}
        self.ambiguous = {p for p, c in self.fam.items() if len(c) >= 2 and c[1][1] >= min_share * sum(n for _, n in c)}
        self.ctx = {mark: collections.defaultdict(dict) for mark in KINDS.values()}
        for k, mark in KINDS.items():
            table = self.ctx[mark]
            for key, n in raw[k].items():
                plain, context, spelling = key.split('\t')
                if plain in self.ambiguous:
                    table[plain].setdefault(context, {})[spelling] = n
        del raw
        # The -a/-ă class: each side's share, and per context.
        self.side = {}
        for p, c in self.fam.items():
            f = dict(c)
            for s, n in c:
                if len(s) >= 4 and s.endswith('a'):
                    m = f.get(s[:-1] + 'ă')
                    if m and min(n, m) >= class_least * (n + m):
                        self.side[s] = 0
                        self.side[s[:-1] + 'ă'] = 1
        self.class_base = (self.klass[(0,)], self.klass[(1,)])
        self.class_ctx = {'<': collections.defaultdict(lambda: [0, 0]), '>': collections.defaultdict(lambda: [0, 0])}
        for key, n in self.klass.items():
            if len(key) == 3:
                self.class_ctx[key[1]][key[2]][key[0]] += n
        self.class_joint = collections.defaultdict(lambda: [0, 0])
        for key, n in self.joint.items():
            side, before, after = key.split('\t')
            self.class_joint[(before, after)][int(side)] += n

    def prune(self, ship=6, shift=0.25, least=6, kinds=('<', '>', '<<', '>>')):
        """What ships: contexts seen `ship` times that move a word's odds (the builder's `informative`)."""
        kept = 0
        for mark in self.ctx:
            for plain, contexts in self.ctx[mark].items():
                family = dict(self.fam[plain])
                total = sum(family.values())
                top = max(family, key=family.get)
                for context in list(contexts):
                    c = contexts[context]
                    seen = sum(c.values())
                    keep = mark in kinds and seen >= ship and (
                        max(c, key=c.get) != top or (seen >= least and abs(c.get(top, 0) / seen - family[top] / total) >= shift))
                    if keep:
                        kept += 1
                    else:
                        del contexts[context]
        return kept


DEFAULT = dict(margin=0.5, weight=2.0, lam={'<': 1.0, '>': 1.0, '<<': 0.0, '>>': 0.0}, start=False, end=False,
               klass=False, class_weight=10.0, class_lam=1.0, joint=False, joint_least=20, class_when='always')


def scores(m, cfg, plain, before, after, before2, after2):
    family = m.fam.get(plain)
    if not family:
        return []
    total = sum(n for _, n in family)
    priors = [(n + 0.5) / (total + 0.5 * len(family)) for _, n in family]
    out = [math.log(p) for p in priors]
    sides = [m.side.get(s) for s, _ in family] if cfg['klass'] else None
    in_class = sides is not None and any(x is not None for x in sides)
    base = m.class_base
    share = (base[0] / (base[0] + base[1]), base[1] / (base[0] + base[1])) if in_class else None
    used_joint = False
    if in_class and cfg['joint'] and before and after:
        row = m.class_joint.get((before, after))
        if row and row[0] + row[1] >= cfg['joint_least']:
            seen = row[0] + row[1]
            ratio = [((row[x] + cfg['class_weight'] * share[x]) / (seen + cfg['class_weight'])) / share[x] for x in (0, 1)]
            used_joint = True
            joint_ratio = ratio
    for mark, context in (('<', before), ('>', after), ('<<', before2), ('>>', after2)):
        lam = cfg['lam'][mark]
        if not context or lam == 0:
            continue
        c = m.ctx[mark].get(plain, {}).get(context)
        # What the class says of this context, as each spelling's share before the word's own sightings.
        q = priors
        if in_class and mark in '<>' and len(mark) == 1:
            if used_joint:
                ratio = joint_ratio if mark == '<' else [1.0, 1.0]
            else:
                row = m.class_ctx[mark].get(context)
                ratio = None
                if row and row[0] + row[1] > 0:
                    seen = row[0] + row[1]
                    ratio = [((row[x] + cfg['class_weight'] * share[x]) / (seen + cfg['class_weight'])) / share[x] for x in (0, 1)]
            if ratio and (cfg['class_when'] == 'always' or not c):
                scaled = [p * (ratio[x] ** cfg['class_lam'] if x is not None else 1.0) for p, x in zip(priors, sides)]
                norm = sum(scaled)
                q = [x / norm for x in scaled]
        if c:
            seen = sum(c.values())
            for i, (spelling, _) in enumerate(family):
                out[i] += lam * math.log((c.get(spelling, 0) + cfg['weight'] * q[i]) / (seen + cfg['weight']) / priors[i])
        elif q is not priors:
            for i in range(len(family)):
                out[i] += lam * math.log(q[i] / priors[i])
    return [(s, x) for (s, _), x in zip(family, out)]


def choice(m, cfg, plain, before, after, before2=None, after2=None):
    scored = scores(m, cfg, plain, before, after, before2, after2)
    if not scored:
        return plain
    best = max(scored, key=lambda s: s[1])
    mine = dict(scored).get(plain)
    if mine is None:
        return best[0]
    return best[0] if best[1] - mine >= cfg['margin'] else plain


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


def evaluate(m, cfg, path, chooser=choice):
    cfg = {**DEFAULT, **cfg}
    stats = collections.Counter()
    errors = []
    for words in sentences(path):
        folded = [w.lower().translate(FOLD) for w in words]
        n = len(words)
        ok = True
        for i, w in enumerate(words):
            if i and w[0].isupper():
                continue  # a name's capital mid-sentence is left to ro.spellings
            want = w.lower()
            if len(want) < 2:
                continue
            before = folded[i - 1] if i else '^' if cfg['start'] else None
            after = folded[i + 1] if i + 1 < n else '$' if cfg['end'] else None
            got = chooser(m, cfg, folded[i], before, after, folded[i - 2] if i >= 2 else None, folded[i + 2] if i + 2 < n else None)
            marked = want != folded[i]
            stats['words'] += 1
            stats['marked' if marked else 'plain'] += 1
            if got == want:
                continue
            ok = False
            kind = ('missed' if got == folded[i] else 'wrong mark') if marked else 'added'
            stats[kind] += 1
            errors.append((kind, want, got, ' '.join(words), i))
        stats['sentences'] += 1
        stats['sentences right'] += ok
    return stats, errors


def report(stats):
    w = stats['words']
    bad = stats['missed'] + stats['wrong mark'] + stats['added']
    return (f"{bad:4d} wrong ({100 * bad / w:.2f}%): missed {stats['missed']:3d}, wrong mark {stats['wrong mark']:3d}, "
            f"added {stats['added']:3d} ({100 * stats['added'] / w:.2f}% of words); sentences right {stats['sentences right']}/{stats['sentences']}")
