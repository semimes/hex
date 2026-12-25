#!/bin/bash
# crosscheck.sh LIST SENTENCES [--end]: the Swift chooser (this branch's source, built on Linux) against the Python port, case by case.
set -e
cd /tmp/rosim
python3 cases.py "$2" $3 > swiftcheck/cases.tsv
./swiftcheck/chooser "$1" < swiftcheck/cases.tsv > swiftcheck/swift-out.tsv
python3 - "$1" <<'PY'
import sys; sys.path.insert(0, '/tmp/rosim')
import sim3
t = sim3.load(sys.argv[1])
cases = [l.rstrip('\n').split('\t') for l in open('swiftcheck/cases.tsv')]
out = [l.rstrip('\n').split('\t') for l in open('swiftcheck/swift-out.tsv')]
assert len(cases) == len(out)
diff = wrong = 0; worst = 0.0
for c, o in zip(cases, out):
    prev, nxt = (None if x == '-' else x for x in c[1:3])
    py = sim3.choice(t, c[0], prev, nxt)
    if py != o[1]:
        diff += 1
        if diff < 6: print('DIFF', c, o[:2], py)
    wrong += o[1] != c[3]
    sc = dict(sim3.scores(t, c[0], prev, nxt))
    sw = o[3].split(' ') if len(o) > 3 and o[3] else []
    for i in range(0, len(sw), 2):
        worst = max(worst, abs(float(sw[i + 1]) - sc[sw[i]]))
print(f'{len(cases)} cases: Swift wrong {wrong}; Swift and Python differ on {diff}; largest score difference {worst:.1e}')
PY
