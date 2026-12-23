#!/usr/bin/env python3
"""Builds HEXKeyboard/TypingModel/ro.diacritics: how Romanian written with its diacritics spells
each word people type without them, and which words around it choose between spellings.

  python3 scripts/build-romanian-diacritics.py OUT TEXT... [--exclude FILE...]
  python3 scripts/build-romanian-diacritics.py OUT --prune FULL

The first writes every context; --prune keeps from such a list only the contexts seen at least
SHIP_CONTEXT times that move a word's odds (`informative`), one line per word, which is what the
keyboard ships.

Lines of the full list, sorted by their key's bytes, "key<TAB>spelling count ...":
  plain             every spelling of a word typed without diacritics, commonest first
  plain<previous    its spellings after that word (folded, as typed without diacritics)
  plain>next        its spellings before that word
Lines of the shipped list, sorted by the word's bytes for HexWordList's bisection,
"plain<TAB>spellings|<previous i n ...|>next i n ...": the spellings as above, or the one alone
without its count, then each context, with its spellings as their positions in the word's.
Only lowercase words count (names keep their capitals elsewhere); ş and ţ read as ș and ț.
Words are a run of letters; a hyphen or apostrophe ends one ("să-mi" is "să" then "mi").
"""
import argparse
import bz2
import collections
import re
import sys
import unicodedata

FOLD = str.maketrans('ăâîșț', 'aaist')
WORD = re.compile(r'[a-zăâîșțA-ZĂÂÎȘȚ]+')
MAX_FAMILIES = 60000
MIN_SHARE = 0.02       # a family is ambiguous when its second spelling has this share or more
MIN_CONTEXT = 3        # contexts seen fewer times are left out
MAX_CONTEXTS = 600     # per family and side
SHIP_CONTEXT = 6       # contexts seen fewer times are left out of the shipped list


def normal(text):
    text = unicodedata.normalize('NFC', text)
    return text.replace('ş', 'ș').replace('ţ', 'ț').replace('Ş', 'Ș').replace('Ţ', 'Ț')


def wiki_lines(path):
    """Article text only (namespace 0): discussion and project pages are written as people type,
    often without diacritics ("multumesc" 457 times beside 849 "mulțumesc")."""
    inside = article = False
    with bz2.open(path, 'rt', encoding='utf-8', errors='ignore') as f:
        for line in f:
            if '<ns>' in line:
                article = '<ns>0</ns>' in line
            if '<text' in line and article:
                inside = True
                line = line[line.index('>') + 1:]
            if not inside:
                continue
            if '</text>' in line:
                inside = False
                line = line[:line.index('</text>')]
            s = line.strip()
            if not s or s[0] in '{|!*#:=<[' or s.startswith('}}'):
                continue
            s = re.sub(r'\[\[(?:[^|\]]*\|)?([^\]]*)\]\]', r'\1', s)
            s = re.sub(r'\{\{[^}]*\}\}|<[^>]+>|&[a-z]+;|\[https?:[^\]]*\]|\'\'+', ' ', s)
            yield s


def tatoeba_lines(path, exclude):
    opener = bz2.open if path.endswith('.bz2') else open
    with opener(path, 'rt', encoding='utf-8') as f:
        for line in f:
            parts = line.rstrip('\n').split('\t')
            if len(parts) >= 3 and key(parts[2]) not in exclude:
                yield parts[2]


def key(sentence):
    return ' '.join(w.lower().translate(FOLD) for w in WORD.findall(normal(sentence)))


def parse(text):
    parts = text.split(' ')
    return {parts[i]: int(parts[i + 1]) for i in range(0, len(parts), 2)}


def informative(family, context, shift=0.25, least=6):
    """Whether a context's spellings differ enough from the word's own to change a choice: its
    commonest spelling is another, or that spelling's share moves by `shift` on `least` sightings."""
    total, seen = sum(family.values()), sum(context.values())
    top = max(family, key=family.get)
    if max(context, key=context.get) != top:
        return True
    return seen >= least and abs(context[top] / seen - family[top] / total) >= shift


def prune(full, out):
    lines = [l.split('\t') for l in open(full, encoding='utf-8').read().splitlines()]
    families = {k: parse(v) for k, v in lines if '<' not in k and '>' not in k}
    contexts = collections.defaultdict(list)
    for key, text in lines:
        plain = key.split('<')[0].split('>')[0]
        context = parse(text)
        if key != plain and sum(context.values()) >= SHIP_CONTEXT and informative(families[plain], context):
            contexts[plain].append((key[len(plain)], key[len(plain) + 1:], context))
    rows = []
    for plain in sorted(families, key=lambda w: w.encode()):
        family = families[plain]
        order = list(family)
        parts = [order[0] if len(order) == 1 else ' '.join(f'{s} {n}' for s, n in family.items())]
        for mark, context, counts in sorted(contexts[plain]):
            parts.append(mark + context + ' ' + ' '.join(f'{order.index(s)} {n}' for s, n in counts.items() if s in family))
        rows.append(plain + '\t' + '|'.join(parts))
    with open(out, 'w', encoding='utf-8') as f:
        f.write('\n'.join(rows) + '\n')
    kept = sum(len(c) for c in contexts.values())
    print(f'{len(rows):,} words, {kept:,} of {len(lines) - len(rows):,} contexts kept', file=sys.stderr)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('out')
    parser.add_argument('texts', nargs='*')
    parser.add_argument('--exclude', nargs='*', default=[])
    parser.add_argument('--prune', metavar='FULL')
    args = parser.parse_args()
    if args.prune:
        return prune(args.prune, args.out)
    exclude = set()
    for path in args.exclude:
        opener = bz2.open if path.endswith('.bz2') else open
        import gzip
        opener = gzip.open if path.endswith('.gz') else opener
        with opener(path, 'rt', encoding='utf-8') as f:
            for line in f:
                if path.endswith('.jsonl'):
                    import json
                    exclude.add(key(json.loads(line)['intended']))
                    continue
                parts = line.rstrip('\n').split('\t')
                exclude.add(key(parts[2] if len(parts) >= 3 else parts[0]))
    exclude.discard('')
    def texts():
        for path in args.texts:
            yield from (wiki_lines(path) if path.endswith('.xml.bz2') else tatoeba_lines(path, exclude)
                        if '.tsv' in path else open(path, encoding='utf-8'))

    def sentences_of(lines):
        for line in lines:
            for sentence in re.split(r'[.!?;:()"«»„”\n]+', normal(line)):
                words = WORD.findall(sentence)
                if len(words) >= 2:
                    yield words, [w.lower().translate(FOLD) for w in words]

    # Pass 1: every spelling of every plain word.
    seen = collections.Counter()
    sentences = 0
    for words, _ in sentences_of(texts()):
        sentences += 1
        seen.update(w for w in words if w == w.lower() and len(w) <= 24)
        if sentences % 2_000_000 == 0:
            print(f'{sentences:,} sentences, {len(seen):,} spellings', file=sys.stderr)
    spellings = collections.defaultdict(collections.Counter)
    for w, n in seen.items():
        if n >= 2:
            spellings[w.translate(FOLD)][w] = n
    del seen
    # Pass 2: the words around the ambiguous ones only (two spellings, the second common enough).
    families = [(p, c) for p, c in spellings.items() if any(s != p for s in c)]
    families.sort(key=lambda pc: -sum(pc[1].values()))
    families = families[:MAX_FAMILIES]
    ambiguous_set = {p for p, c in families
                     if len(c) >= 2 and c.most_common(2)[1][1] >= MIN_SHARE * sum(c.values())}
    left = collections.defaultdict(collections.Counter)
    right = collections.defaultdict(collections.Counter)
    print(f'{len(ambiguous_set):,} ambiguous words; reading their contexts', file=sys.stderr)
    for words, folded in sentences_of(texts()):
        for i, (w, plain) in enumerate(zip(words, folded)):
            if plain in ambiguous_set and w == w.lower():
                if i:
                    left[plain][(folded[i - 1], w)] += 1
                if i + 1 < len(words):
                    right[plain][(folded[i + 1], w)] += 1
    out_lines = []
    ambiguous = 0
    for plain, counts in families:
        ranked = counts.most_common()
        out_lines.append(plain + '\t' + ' '.join(f'{s} {n}' for s, n in ranked))
        if plain not in ambiguous_set:
            continue
        ambiguous += 1
        for tag, table in (('<', left), ('>', right)):
            by_context = collections.defaultdict(collections.Counter)
            for (context, spelled), n in table[plain].items():
                by_context[context][spelled] += n
            kept = sorted(((c, v) for c, v in by_context.items() if sum(v.values()) >= MIN_CONTEXT),
                          key=lambda cv: -sum(cv[1].values()))[:MAX_CONTEXTS]
            for context, v in kept:
                out_lines.append(plain + tag + context + '\t' + ' '.join(f'{s} {n}' for s, n in v.most_common()))
    out_lines.sort(key=lambda line: line.split('\t')[0].encode())
    with open(args.out, 'w', encoding='utf-8') as f:
        f.write('\n'.join(out_lines) + '\n')
    print(f'{sentences:,} sentences; {len(families):,} plain words, {ambiguous:,} ambiguous; '
          f'{len(out_lines):,} lines', file=sys.stderr)


if __name__ == '__main__':
    main()
