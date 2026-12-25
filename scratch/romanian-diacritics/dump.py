"""Dump a source as sentences, one per line, tokens as the builder reads them (cased, letters only).
Usage: dump.py KIND PATH OUT [EXCLUDE...]   KIND: wiki | tatoeba | text"""
import gzip, importlib.util, json, re, sys

spec = importlib.util.spec_from_file_location('b', '/home/user/workspace/repo/ios/scripts/build-romanian-diacritics.py')
b = importlib.util.module_from_spec(spec); spec.loader.exec_module(b)

kind, path, out = sys.argv[1:4]
exclude = set()
for p in sys.argv[4:]:
    if p.endswith('.jsonl'):
        exclude |= {b.key(json.loads(l)['intended']) for l in open(p, encoding='utf-8')}
    elif p.endswith('.gz'):
        exclude |= {b.key(l.rstrip('\n').split('\t')[2]) for l in gzip.open(p, 'rt', encoding='utf-8')}
    else:
        exclude |= {b.key(l) for l in open(p, encoding='utf-8')}
exclude.discard('')
if kind == 'wiki':
    lines = b.wiki_lines(path)
elif kind == 'tatoeba':
    lines = b.tatoeba_lines(path, exclude)
else:
    opener = gzip.open if path.endswith('.gz') else open
    lines = opener(path, 'rt', encoding='utf-8', errors='ignore')
n = 0
with gzip.open(out, 'wt', encoding='utf-8', compresslevel=1) as f:
    for line in lines:
        for sentence in re.split(r'[.!?;:()"«»„”\n]+', b.normal(line)):
            words = b.WORD.findall(sentence)
            if len(words) >= 2:
                f.write(' '.join(words) + '\n'); n += 1
print(n, 'sentences', file=sys.stderr)
