#!/usr/bin/env python3
"""Builds HEXKeyboard/TypingModel/ro.diacritics: how Romanian written with its diacritics spells
each word people type without them, and which words around it choose between spellings.

  python3 scripts/build-romanian-diacritics.py OUT.txt.gz --text DUMP.xml.bz2
  python3 scripts/build-romanian-diacritics.py OUT TEXT... [--exclude FILE...]
  python3 scripts/build-romanian-diacritics.py OUT --prune FULL

--text writes a MediaWiki dump's article text once, a paragraph a line with an empty line between
pages, so counting need not read the dump twice. It leaves out pages written without diacritics or
in an older spelling (î inside a word, "cînd", "sînt"; ĕ and ŭ). The second form counts TEXT into
a full list: such files, a dump itself, Tatoeba's detailed export (.tsv, .tsv.bz2), or other text
of a paragraph or sentence a line (.txt, .txt.gz). --prune keeps from a full list only the
contexts seen at least SHIP_CONTEXT times that move a word's odds (`informative`), one line per
word, which is what the keyboard ships.

Lines of the full list, sorted by their key's bytes, "key<TAB>spelling count ...":
  plain             every spelling of a word typed without diacritics, commonest first
  plain<previous    its spellings after that word (folded, as typed without diacritics)
  plain>next        its spellings before that word
  -a  -a<previous  -a>next    the same counts over every word with one form ending in "a" and
                    another in "ă" (`forms`: "școala", "școală"), as "a N ă M"
"^" as the word before is a sentence's start and "$" as the word after its end.
Lines of the shipped list, sorted by the word's bytes for HexWordList's bisection,
"plain<TAB>spellings|<previous i n ...|>next i n ...": the spellings as above, or the one alone
without its count, then each context, with its spellings as their positions in the word's. The
forms' lines are "-a<previous<TAB>N M".
Only lowercase words count (names keep their capitals elsewhere), and a sentence's first word
when its lowercase spelling is one; ş and ţ read as ș and ț. Words are a run of letters; a hyphen
or apostrophe ends one ("să-mi" is "să" then "mi"). A word with a letter outside Romanian's
("café") ends the run of words it is in, as ; : ( ) and quotes do.
"""
import argparse
import bz2
import collections
import gzip
import json
import math
import re
import subprocess
import sys
import unicodedata

FOLD = str.maketrans('ăâîșț', 'aaist')
LETTERS = 'a-zăâîșțA-ZĂÂÎȘȚ'
WORD = re.compile(f'[{LETTERS}]+')
LOWER = re.compile(f'(?<![{LETTERS}])[a-zăâîșț]{{1,24}}(?![{LETTERS}])')
MARKED = re.compile(f'[{LETTERS}]*[ăâîșțĂÂÎȘȚ][{LETTERS}]*')
FOREIGN = re.compile(rf'[^\W\d_]*[^\W\d_{LETTERS}][^\W\d_]*')
OLD_LETTERS = re.compile(r'[^\W\d_]*[ĕŭĔŬ][^\W\d_]*')
INNER_I = re.compile(r'[a-zăâșț]+î[a-zăâîșț]+')
MARKS = re.compile(r'([.!?;:()"«»„”]+)')
# After these, î inside a word is today's spelling ("reîncepe", "neînțeles", "bineînțeles").
PREFIXES = {'re', 'ne', 'de', 'dez', 'des', 'pre', 'prea', 'bine', 'sub', 'semi', 'supra', 'auto', 'nemai',
            'contra', 'ultra', 'super', 'co', 'anti', 'rea', 'ori', 'post', 'inter'}
ROMANIAN = str.maketrans(dict.fromkeys([*map(chr, range(128)), *'ăâîșțĂÂÎȘȚ']))
START, END = '^', '$'
MAX_FAMILIES = 60000
MIN_SHARE = 0.02       # a family is ambiguous when its second spelling has this share or more
MIN_SECOND = 5000      # ... or was seen this often ("in" beside "în", "si" beside "și")
MIN_CONTEXT = 3        # contexts seen fewer times are left out
MAX_CONTEXTS = 600     # per family and side
SHIP_CONTEXT = 6       # contexts seen fewer times are left out of the shipped list
CONTEXT_WEIGHT = 2.0   # RomanianDiacritics.contextWeight
FORM_SHARE = 0.05      # RomanianDiacritics.endingShare: the rarer form's share of its pair
FORM_WEIGHT = 10.0     # RomanianDiacritics.endingWeight
FORM_CONTEXT = 20      # the forms' contexts seen fewer times are left out
FORM_SHIFT = 0.4       # ... and those that move the odds between the forms by less (log odds)


def normal(text):
    """NFC, ş ţ as ș ț, and a word with a letter outside Romanian's as a break between words."""
    text = unicodedata.normalize('NFC', text)
    text = text.replace('ş', 'ș').replace('ţ', 'ț').replace('Ş', 'Ș').replace('Ţ', 'Ț')
    # Few lines have such a letter: look for one before the slower search for its word.
    return FOREIGN.sub(';', text) if any(c.isalpha() for c in text.translate(ROMANIAN)) else text


def old_spelling(word):
    """Whether a lowercase word is spelled as before 1993, with î inside it ("cînd", "mîna")."""
    at = word.find('î', 1)
    while 0 < at < len(word) - 1:
        if not (word[:at].translate(FOLD) in PREFIXES and word[at + 1] in 'nm'):
            return True
        at = word.find('î', at + 1)
    return False


def wiki_pages(path):
    """Each article's lines of text (namespace 0): discussion and project pages are written as
    people type, often without diacritics ("multumesc" 457 times beside 849 "mulțumesc")."""
    inside = article = False
    lines = []
    with subprocess.Popen(['bzcat', path], stdout=subprocess.PIPE, encoding='utf-8', errors='ignore') as dump:
        for line in dump.stdout:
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
                lines.append(re.sub(r'\{\{[^}]*\}\}|<[^>]+>|&[a-z]+;|\[https?:[^\]]*\]|\'\'+', ' ', s))
            if last:
                inside = False
                yield lines
                lines = []


def wiki_lines(path, stats=None):
    """The lines of a dump's articles written with diacritics in today's spelling, an empty line
    after each page. Short pages are kept: too few words to tell."""
    stats = collections.Counter() if stats is None else stats
    for page in wiki_pages(path):
        stats['pages'] += 1
        text = unicodedata.normalize('NFC', '\n'.join(page))
        words = len(WORD.findall(text))
        if words >= 50:
            if len(MARKED.findall(text.replace('ş', 'ș').replace('ţ', 'ț'))) < 0.10 * words:
                stats['pages without diacritics'] += 1
                continue
            old = sum(old_spelling(w) for w in INNER_I.findall(text.lower())) + len(OLD_LETTERS.findall(text))
            if old > 0.004 * words:
                stats['pages in an older spelling'] += 1
                continue
        yield from page
        yield ''


def text_lines(path, exclude=frozenset()):
    """A source's lines, normalised; an empty line starts a new page or paragraph."""
    if path.endswith('.xml.bz2'):
        yield from map(normal, wiki_lines(path))
    elif '.tsv' in path:
        with (bz2.open if path.endswith('.bz2') else open)(path, 'rt', encoding='utf-8') as f:
            for line in f:
                parts = line.rstrip('\n').split('\t')
                if len(parts) >= 3 and key(parts[2]) not in exclude:
                    yield normal(parts[2])
                    yield ''
    else:
        with (gzip.open if path.endswith('.gz') else open)(path, 'rt', encoding='utf-8', errors='ignore') as f:
            yield from map(normal, f)


def key(sentence):
    return ' '.join(w.lower().translate(FOLD) for w in WORD.findall(normal(sentence)))


def runs(lines):
    """Each run of words between marks, as (words, starts, ends): whether a sentence starts at its
    first word and ends at its last. A line starts one after a line that ended one or an empty
    line, so a poem's lines aren't each a sentence; only . ! ? end one."""
    start = True
    for line in lines:
        if not line.strip():
            start = True
            continue
        parts = MARKS.split(line)
        for k in range(0, len(parts), 2):
            words = WORD.findall(parts[k])
            end = k + 1 < len(parts) and any(c in '.!?' for c in parts[k + 1])
            if words:
                yield words, start, end
            start = end or (start and not words)


def parse(text):
    parts = text.split(' ')
    return {parts[i]: int(parts[i + 1]) for i in range(0, len(parts), 2)}


def forms(family):
    """{spelling: side} for a word's pairs of forms that differ by a final "a" (side 0) or "ă"
    (side 1), four letters or more, the rarer with FORM_SHARE of the pair: "școala" and "școală",
    not "daca" beside "dacă" (`RomanianDiacritics.endings`)."""
    sides = {}
    for spelling, n in family.items():
        if len(spelling) >= 4 and spelling.endswith('a'):
            other = spelling[:-1] + 'ă'
            m = family.get(other, 0)
            if min(n, m) > 0 and min(n, m) >= FORM_SHARE * (n + m):
                sides[spelling], sides[other] = 0, 1
    return sides


def shares(family):
    total = sum(family.values())
    return {s: (n + 0.5) / (total + 0.5 * len(family)) for s, n in family.items()}


def form_odds(all_forms, here):
    """How much likelier than usual the forms end in "a", and in "ă", in a context seen `here`
    times each way (`RomanianDiacritics.endingOdds`)."""
    total, seen = sum(all_forms), sum(here)
    return [(here[x] + FORM_WEIGHT * all_forms[x] / total) / (seen + FORM_WEIGHT) / (all_forms[x] / total) for x in (0, 1)]


def expected(family, odds):
    """A word's spellings' shares beside a word that moves its forms by `odds`, or its own."""
    share = shares(family)
    sides = forms(family) if odds else {}
    if not sides:
        return share
    moved = {s: p * (odds[sides[s]] if s in sides else 1) for s, p in share.items()}
    total = sum(moved.values())
    return {s: p / total for s, p in moved.items()}


def informative(usual, context, shift=0.25, least=6):
    """Whether a context's spellings differ enough from the `usual` shares there to change a
    choice: its commonest spelling is another, or that spelling's share moves by `shift` on
    `least` sightings."""
    seen = sum(context.values())
    top = max(usual, key=usual.get)
    if max(context, key=context.get) != top:
        return True
    return seen >= least and abs(context.get(top, 0) / seen - usual[top]) >= shift


def prune(full, out):
    lines = [l.split('\t') for l in open(full, encoding='utf-8').read().splitlines()]
    families = {k: parse(v) for k, v in lines if '<' not in k and '>' not in k and not k.startswith('-')}
    # The forms' own lines first: a word's context is then weighed against what they leave of it.
    all_forms, form_rows = (0, 0), {}
    for k, v in lines:
        if k == '-a':
            all_forms = (parse(v).get('a', 0), parse(v).get('ă', 0))
    for k, v in lines:
        if k.startswith('-a') and k != '-a' and min(all_forms) > 0:
            here = (parse(v).get('a', 0), parse(v).get('ă', 0))
            odds = form_odds(all_forms, here)
            if sum(here) >= FORM_CONTEXT and abs(math.log(odds[0] / odds[1])) >= FORM_SHIFT:
                form_rows[k[2:]] = (here, odds)
    contexts = collections.defaultdict(list)
    for k, text in lines:
        if k.startswith('-') or ('<' not in k and '>' not in k):
            continue
        plain = k.split('<')[0].split('>')[0]
        context = parse(text)
        if sum(context.values()) < SHIP_CONTEXT:
            continue
        odds = form_rows.get(k[len(plain):], (None, None))[1]
        if informative(expected(families[plain], odds), context):
            contexts[plain].append((k[len(plain)], k[len(plain) + 1:], context))
    rows = []
    for plain, family in families.items():
        order = list(family)
        parts = [order[0] if len(order) == 1 else ' '.join(f'{s} {n}' for s, n in family.items())]
        for mark, context, counts in sorted(contexts[plain]):
            parts.append(mark + context + ' ' + ' '.join(f'{order.index(s)} {n}' for s, n in counts.items() if s in family))
        rows.append(plain + '\t' + '|'.join(parts))
    if form_rows:
        rows.append(f'-a\t{all_forms[0]} {all_forms[1]}')
        rows += [f'-a{k}\t{here[0]} {here[1]}' for k, (here, _) in form_rows.items()]
    rows.sort(key=lambda row: row.split('\t')[0].encode())
    with open(out, 'w', encoding='utf-8') as f:
        f.write('\n'.join(rows) + '\n')
    kept = sum(len(c) for c in contexts.values())
    print(f'{len(families):,} words, {kept:,} of {len(lines) - len(families):,} contexts kept, '
          f"{len(form_rows):,} of the forms'", file=sys.stderr)


def excluded(paths):
    exclude = set()
    for path in paths:
        opener = gzip.open if path.endswith('.gz') else bz2.open if path.endswith('.bz2') else open
        with opener(path, 'rt', encoding='utf-8') as f:
            for line in f:
                if path.endswith('.jsonl'):
                    exclude.add(key(json.loads(line)['intended']))
                    continue
                parts = line.rstrip('\n').split('\t')
                exclude.add(key(parts[2] if len(parts) >= 3 else parts[0]))
    exclude.discard('')
    return exclude


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('out')
    parser.add_argument('texts', nargs='*')
    parser.add_argument('--exclude', nargs='*', default=[])
    parser.add_argument('--prune', metavar='FULL')
    parser.add_argument('--text', metavar='DUMP')
    args = parser.parse_args()
    if args.prune:
        return prune(args.prune, args.out)
    if args.text:
        stats = collections.Counter()
        with gzip.open(args.out, 'wt', encoding='utf-8', compresslevel=1) as f:
            for line in wiki_lines(args.text, stats):
                f.write(normal(line) + '\n')
        return print(dict(stats), file=sys.stderr)
    exclude = excluded(args.exclude)

    def texts():
        for path in args.texts:
            yield from text_lines(path, exclude)
            yield ''

    # Pass 1: every spelling of every plain word, in today's spelling.
    seen = collections.Counter()
    for n, line in enumerate(texts()):
        seen.update(LOWER.findall(line))
        if n % 5_000_000 == 0 and n:
            print(f'{n:,} lines, {len(seen):,} spellings', file=sys.stderr)
    spellings = collections.defaultdict(collections.Counter)
    for w, n in seen.items():
        if n >= 2 and not old_spelling(w):
            spellings[w.translate(FOLD)][w] = n
    del seen
    # Pass 2: the words around the ambiguous ones only (two spellings, the second common enough),
    # and around every form in "a" or "ă" together.
    def two_spellings(c):
        return len(c) >= 2 and c.most_common(2)[1][1] >= min(MIN_SHARE * sum(c.values()), MIN_SECOND)

    # A word written plain but for a slip ("fi" beside a "fî" seen 11 times) is left out: nothing
    # would choose or offer its marked spelling.
    families = [(p, c) for p, c in spellings.items()
                if any(s != p for s in c) and (c.most_common(1)[0][0] != p or two_spellings(c))]
    families.sort(key=lambda pc: -sum(pc[1].values()))
    families = families[:MAX_FAMILIES]
    ambiguous = {p: c for p, c in families if two_spellings(c)}
    sides = {s: side for _, c in families for s, side in forms(c).items()}
    left = collections.defaultdict(collections.Counter)
    right = collections.defaultdict(collections.Counter)
    form_left, form_right, form_all = collections.Counter(), collections.Counter(), [0, 0]
    print(f'{len(ambiguous):,} ambiguous words, {len(sides) // 2:,} pairs of forms; reading their contexts', file=sys.stderr)
    sentences = 0
    for words, starts, ends in runs(texts()):
        sentences += starts
        lower = ' '.join(words).lower()
        folded = lower.translate(FOLD).split(' ')
        last = len(words) - 1
        for i, plain in enumerate(folded):
            if plain not in ambiguous:
                continue
            w = words[i]
            if not w.islower():
                # A sentence's first word has its capital from its place, not from being a name.
                if i or not starts or not w[1:].islower() and len(w) > 1:
                    continue
                w = w.lower()
                if w not in ambiguous[plain]:
                    continue
            before = folded[i - 1] if i else START if starts else None
            after = folded[i + 1] if i < last else END if ends else None
            if before:
                left[plain][(before, w)] += 1
            if after:
                right[plain][(after, w)] += 1
            side = sides.get(w)
            if side is not None:
                form_all[side] += 1
                if before:
                    form_left[(before, side)] += 1
                if after:
                    form_right[(after, side)] += 1
    out_lines = []
    for plain, counts in families:
        out_lines.append(plain + '\t' + ' '.join(f'{s} {n}' for s, n in counts.most_common()))
        if plain not in ambiguous:
            continue
        for tag, table in (('<', left), ('>', right)):
            by_context = collections.defaultdict(collections.Counter)
            for (context, spelled), n in table[plain].items():
                by_context[context][spelled] += n
            kept = sorted(((c, v) for c, v in by_context.items() if sum(v.values()) >= MIN_CONTEXT),
                          key=lambda cv: -sum(cv[1].values()))[:MAX_CONTEXTS]
            for context, v in kept:
                out_lines.append(plain + tag + context + '\t' + ' '.join(f'{s} {n}' for s, n in v.most_common()))
    out_lines.append(f'-a\ta {form_all[0]} ă {form_all[1]}')
    for tag, table in (('<', form_left), ('>', form_right)):
        for context in {c for c, _ in table}:
            a, ă = table[(context, 0)], table[(context, 1)]
            if a + ă >= MIN_CONTEXT:
                out_lines.append(f'-a{tag}{context}\ta {a} ă {ă}')
    out_lines.sort(key=lambda line: line.split('\t')[0].encode())
    with open(args.out, 'w', encoding='utf-8') as f:
        f.write('\n'.join(out_lines) + '\n')
    print(f'{sentences:,} sentences; {len(families):,} plain words, {len(ambiguous):,} ambiguous; '
          f'{len(out_lines):,} lines', file=sys.stderr)


if __name__ == '__main__':
    main()
