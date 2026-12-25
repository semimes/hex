"""rocount.py's ctx, faster: contexts only for words whose second spelling has 1% (plan 'ambiguous'),
tokens found by three regex passes a piece instead of per-word work.
  rocount2.py PLAN.pkl OUT.pkl [--min N] [--no-edges] SRC [--exclude FILE...]"""
import collections, os, pickle, sys
import rocount as r
from rocount import FOLD, WORD, SPLIT, INNER_I, Table


def pieces(line, edges=True):
    parts = SPLIT.split(line)
    start = edges
    for k in range(0, len(parts), 2):
        text = parts[k]
        words = WORD.findall(text)
        mark = parts[k + 1] if k + 1 < len(parts) else ('\n' if edges else '')
        end = any(c in '.!?\n' for c in mark)
        if len(words) >= 2:
            low = text.lower()
            if not (INNER_I.search(low) and r.old_words(text)):
                yield words, WORD.findall(low), WORD.findall(low.translate(FOLD)), start, end
        start = end or (start and not words)


def ctx(plan_path, out, src, least, edges, exclude):
    plan = pickle.load(open(plan_path, 'rb'))
    amb, known, classes, vocab2 = plan['ambiguous'], plan['known'], plan['classes'], plan['vocab2']
    seen = collections.Counter()
    tables = {k: Table(least, 28 if k in ('left', 'right') else 27) for k in ('left', 'right', 'left2', 'right2')}
    left, right, left2, right2 = (tables[k] for k in ('left', 'right', 'left2', 'right2'))
    klass = collections.Counter()
    joint = Table(min(least, 2))
    stats = collections.Counter()
    for line in r.lines_of(src, exclude, stats):
        for words, lower, folded, starts, ends in pieces(line, edges):
            stats['sentences'] += 1
            if stats['sentences'] % 1_000_000 == 0:
                print(f"{stats['sentences']:,} sentences; {len(left.counts):,} left, {len(left2.counts):,} left2, "
                      f"{len(joint.counts):,} joint, {len(seen):,} spellings", file=sys.stderr, flush=True)
            n = len(words)
            if len(lower) != n or len(folded) != n:
                continue
            stats['tokens'] += n
            seen.update(words)
            for i, p in enumerate(folded):
                if p not in amb:
                    continue
                w = words[i]
                if w != lower[i]:
                    # A sentence's first word has its capital from its place, not from being a name.
                    if not (i == 0 and starts and w[1:] == lower[i][1:] and lower[i] in known):
                        continue
                    w = lower[i]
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
    spellings = {w: c for w, c in seen.items() if c >= min(least, 2) and len(w) <= 24 and w == w.lower()}
    with open(out + '.tmp', 'wb') as f:
        pickle.dump({'seen': spellings, 'class': klass, 'joint': joint.counts, 'stats': stats,
                     **{k: t.counts for k, t in tables.items()}}, f)
    os.replace(out + '.tmp', out)
    print(src, dict(stats), {k: len(t.counts) for k, t in tables.items()}, len(klass), 'class rows',
          len(joint.counts), 'joint', file=sys.stderr)


if __name__ == '__main__':
    args = sys.argv[1:]
    least, edges, exclude = 1, True, []
    if '--exclude' in args:
        at = args.index('--exclude'); exclude = args[at + 1:]; del args[at:]
    if '--min' in args:
        at = args.index('--min'); least = int(args[at + 1]); del args[at:at + 2]
    if '--no-edges' in args:
        args.remove('--no-edges'); edges = False
    ctx(args[0], args[1], args[2], least, edges, r.exclusions(exclude))
