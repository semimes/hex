"""Streaming counts for the Romanian diacritics experiments (scratch; the builder gets the final form).
  rocount.py spell OUT.pkl SRC...                  lowercase spelling counts of small sources
  rocount.py plan PLAN.pkl SHIPPED SPELL.pkl...    candidate families, the -a/-ă class, skip vocabulary
  rocount.py ctx PLAN.pkl OUT.pkl [--min N] [--no-edges] SRC [--exclude FILE...]
SRC: a MediaWiki dump (.xml.bz2, read page by page), Tatoeba's detailed export (.tsv.bz2) or text, one
sentence or paragraph a line (.txt, .txt.gz). --min N keeps a context only from its Nth sighting (a
one-byte counting filter in front of the dicts), which bounds memory on Wikipedia. --no-edges: a line's
first and last words are no sentence's (verse)."""
import bz2, collections, gzip, json, pickle, re, sys, unicodedata, zlib

FOLD = str.maketrans('ăâîșț', 'aaist')
LETTERS = 'a-zăâîșțA-ZĂÂÎȘȚ'
WORD = re.compile(f'[{LETTERS}]+')
MARKED = re.compile(f'[{LETTERS}]*[ăâîșțĂÂÎȘȚ][{LETTERS}]*')
INNER_I = re.compile(r'[a-zăâșț]+î[a-zăâîșț]+')
SPLIT = re.compile(r'([.!?;:()"«»„”\n]+)')
# Prefixes after which î is today's spelling inside a word ("reîncepe", "neînțeles").
PREFIX = ('re', 'ne', 'de', 'dez', 'pre', 'bine', 'sub', 'semi', 'supra', 'auto', 'intr', 'nemai', 'prea',
          'contra', 'ultra', 'super', 'co', 'anti', 'rea', 'ori', 'nici', 'des', 'in', 'post', 'inter')


def normal(text):
    text = unicodedata.normalize('NFC', text)
    return text.replace('ş', 'ș').replace('ţ', 'ț').replace('Ş', 'Ș').replace('Ţ', 'Ț')


def key(sentence):
    return ' '.join(w.lower().translate(FOLD) for w in WORD.findall(normal(sentence)))


def old_words(text):
    """Words spelled as before 1993, î inside the word (\"cînd\", \"mîna\", \"sînt\")."""
    return sum(1 for m in INNER_I.finditer(text.lower()) if m.group()[:m.group().index('î')].translate(FOLD) not in PREFIX)


def wiki_pages(path):
    inside = article = False
    lines = []
    import io, subprocess
    proc = subprocess.Popen(['bzcat', path], stdout=subprocess.PIPE, bufsize=1 << 20)
    with io.TextIOWrapper(proc.stdout, encoding='utf-8', errors='ignore') as f:
        import os
        shard, shards = (int(x) for x in os.environ.get('SHARD', '0/1').split('/'))
        page = -1
        for line in f:
            if '<page>' in line:
                page += 1
            if page % shards != shard:
                continue
            if '<ns>' in line:
                article = '<ns>0</ns>' in line
            if '<text' in line and article:
                inside = True
                line = line[line.index('>') + 1:]
            if not inside:
                continue
            last = '</text>' in line
            if last:
                line = line[:line.index('</text>')]
            s = line.strip()
            if s and s[0] not in '{|!*#:=<[' and not s.startswith('}}'):
                s = re.sub(r'\[\[(?:[^|\]]*\|)?([^\]]*)\]\]', r'\1', s)
                s = re.sub(r'\{\{[^}]*\}\}|<[^>]+>|&[a-z]+;|\[https?:[^\]]*\]|\'\'+', ' ', s)
                lines.append(normal(s))
            if last:
                inside = False
                yield lines
                lines = []


def kept_page(lines, stats):
    """Whether a page is written with diacritics in today's spelling."""
    text = '\n'.join(lines)
    n = len(WORD.findall(text))
    if n < 50:
        return True
    if len(MARKED.findall(text)) < 0.10 * n:
        stats['pages without diacritics'] += 1
        return False
    if old_words(text) > 0.004 * n:
        stats['pages in the old spelling'] += 1
        return False
    return True


def lines_of(src, exclude, stats):
    if src.endswith('.xml.bz2'):
        for page in wiki_pages(src):
            stats['pages'] += 1
            if kept_page(page, stats):
                yield from page
    elif '.tsv' in src:
        opener = bz2.open if src.endswith('.bz2') else open
        with opener(src, 'rt', encoding='utf-8') as f:
            for line in f:
                parts = line.rstrip('\n').split('\t')
                if len(parts) >= 3 and key(parts[2]) not in exclude:
                    yield normal(parts[2])
    else:
        opener = gzip.open if src.endswith('.gz') else open
        with opener(src, 'rt', encoding='utf-8', errors='ignore') as f:
            for line in f:
                yield normal(line)


def pieces(line, edges=True):
    """(words, starts, ends) for each run of words between marks: whether it starts and ends a sentence."""
    parts = SPLIT.split(line)
    start = edges
    for k in range(0, len(parts), 2):
        words = WORD.findall(parts[k])
        mark = parts[k + 1] if k + 1 < len(parts) else ('\n' if edges else '')
        end = any(c in '.!?\n' for c in mark)
        if len(words) >= 2 and not (INNER_I.search(parts[k].lower()) and old_words(parts[k])):
            yield words, start, end
        start = end or (start and not words)


def exclusions(paths):
    exclude = set()
    for p in paths:
        if p.endswith('.jsonl'):
            exclude |= {key(json.loads(l)['intended']) for l in open(p, encoding='utf-8')}
        elif p.endswith('.gz'):
            exclude |= {key(l.rstrip('\n').split('\t')[2]) for l in gzip.open(p, 'rt', encoding='utf-8')}
        else:
            exclude |= {key(l) for l in open(p, encoding='utf-8')}
    exclude.discard('')
    return exclude


def spell(out, srcs):
    seen = collections.Counter()
    stats = collections.Counter()
    for src in srcs:
        for line in lines_of(src, set(), stats):
            for words, _, _ in pieces(line):
                seen.update(w for w in words if w == w.lower() and len(w) <= 24)
    pickle.dump(seen, open(out, 'wb'))
    print(len(seen), 'spellings', sum(seen.values()), 'tokens', dict(stats), file=sys.stderr)


def shipped_families(path):
    families = {}
    for line in open(path, encoding='utf-8'):
        plain, _, text = line.rstrip('\n').partition('\t')
        parts = text.split('|')[0].split(' ')
        families[plain] = {parts[0]: 0} if len(parts) == 1 else {parts[i]: int(parts[i + 1]) for i in range(0, len(parts), 2)}
    return families


def a_class(family, least=0.05):
    """{spelling: side} for a word's pairs that differ by a final a (side 0) or ă (side 1), four letters
    or more, each side with `least` of the pair: \"școala\" and \"școală\", not \"daca\" beside \"dacă\"."""
    out = {}
    for s, n in family.items():
        if len(s) >= 4 and s.endswith('a'):
            other = s[:-1] + 'ă'
            m = family.get(other)
            if m and min(n, m) >= least * (n + m):
                out[s] = 0
                out[other] = 1
    return out


def plan(out, shipped, spells):
    families = collections.defaultdict(collections.Counter)
    for plain, f in shipped_families(shipped).items():
        families[plain].update({s: max(n, 1) for s, n in f.items()})
    tokens = collections.Counter()
    for path in spells:
        for w, n in pickle.load(open(path, 'rb')).items():
            tokens[w.translate(FOLD)] += n
            if n >= 2:
                families[w.translate(FOLD)][w] += n
    candidates = {p for p, f in families.items() if len(f) >= 2}
    known = {s for p in candidates for s in families[p]}
    classes = {}
    for p in candidates:
        classes.update(a_class(families[p]))
    vocab2 = {w for w, _ in tokens.most_common(3000)}
    pickle.dump({'candidates': candidates, 'known': known, 'classes': classes, 'vocab2': vocab2}, open(out, 'wb'))
    print(len(candidates), 'candidate families;', len(classes) // 2, 'a/ă pairs', file=sys.stderr)


class Table:
    def __init__(self, least, bits=27):
        self.counts = {}
        self.least = least
        self.mask = (1 << bits) - 1
        self.filter = bytearray(1 << bits) if least > 1 else None

    def bump(self, key):
        n = self.counts.get(key)
        if n is not None:
            self.counts[key] = n + 1
        elif self.filter is None:
            self.counts[key] = 1
        else:
            h = zlib.crc32(key.encode()) & self.mask
            seen = self.filter[h] + 1
            if seen >= self.least:
                self.counts[key] = self.least
            else:
                self.filter[h] = seen


def ctx(plan_path, out, src, least, edges, exclude):
    plan = pickle.load(open(plan_path, 'rb'))
    candidates, known, classes, vocab2 = plan['candidates'], plan['known'], plan['classes'], plan['vocab2']
    seen = Table(min(least, 2))
    tables = {k: Table(least, 28 if k in ('left', 'right') else 27) for k in ('left', 'right', 'left2', 'right2')}
    left, right, left2, right2 = (tables[k] for k in ('left', 'right', 'left2', 'right2'))
    klass = collections.Counter()           # (side,) and (side, mark, context)
    joint = Table(min(least, 2))            # the class's side between a word before and one after
    stats = collections.Counter()
    for line in lines_of(src, exclude, stats):
        for words, starts, ends in pieces(line, edges):
            stats['sentences'] += 1
            if stats['sentences'] % 1_000_000 == 0:
                print(f"{stats['sentences']:,} sentences; {len(left.counts):,} left, {len(left2.counts):,} left2, "
                      f"{len(joint.counts):,} joint", file=sys.stderr, flush=True)
            lower = [w.lower() for w in words]
            folded = [w.translate(FOLD) for w in lower]
            n = len(words)
            stats['tokens'] += n
            for i, w in enumerate(words):
                if len(w) > 24:
                    continue
                if w != lower[i]:
                    # A sentence's first word has its capital from its place, not from being a name.
                    if not (i == 0 and starts and w[1:] == lower[i][1:] and lower[i] in known):
                        continue
                    w = lower[i]
                else:
                    seen.bump(w)
                p = folded[i]
                if p not in candidates:
                    continue
                before = folded[i - 1] if i else '^' if starts else None
                after = folded[i + 1] if i + 1 < n else '$' if ends else None
                if before:
                    left.bump(f'{p}\t{before}\t{w}')
                if after:
                    right.bump(f'{p}\t{after}\t{w}')
                if i >= 2 and folded[i - 2] in vocab2:
                    left2.bump(f'{p}\t{folded[i - 2]}\t{w}')
                if i + 2 < n and folded[i + 2] in vocab2:
                    right2.bump(f'{p}\t{folded[i + 2]}\t{w}')
                side = classes.get(w)
                if side is not None:
                    klass[(side,)] += 1
                    if before:
                        klass[(side, '<', before)] += 1
                    if after:
                        klass[(side, '>', after)] += 1
                    if before and after:
                        joint.bump(f'{side}\t{before}\t{after}')
    with open(out + '.tmp', 'wb') as f:
        pickle.dump({'seen': seen.counts, 'class': klass, 'joint': joint.counts, 'stats': stats,
                     **{k: t.counts for k, t in tables.items()}}, f)
    import os
    os.replace(out + '.tmp', out)
    print(src, dict(stats), {k: len(t.counts) for k, t in tables.items()}, len(klass), 'class rows',
          len(joint.counts), 'joint', file=sys.stderr)


if __name__ == '__main__':
    mode = sys.argv[1]
    if mode == 'spell':
        spell(sys.argv[2], sys.argv[3:])
    elif mode == 'plan':
        plan(sys.argv[2], sys.argv[3], sys.argv[4:])
    else:
        args = sys.argv[2:]
        least, edges, exclude = 1, True, []
        if '--exclude' in args:
            at = args.index('--exclude'); exclude = args[at + 1:]; del args[at:]
        if '--min' in args:
            at = args.index('--min'); least = int(args[at + 1]); del args[at:at + 2]
        if '--no-edges' in args:
            args.remove('--no-edges'); edges = False
        ctx(args[0], args[1], args[2], least, edges, exclusions(exclude))
