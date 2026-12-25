"""cases.py SENTENCES [--start] > cases.tsv: one case a word (plain, previous, next), as the sims type them."""
import sys
sys.path.insert(0, '/tmp/rosim')
import sim
start = '--start' in sys.argv
for words in sim.sentences(sys.argv[1]):
    folded = [w.lower().translate(sim.FOLD) for w in words]
    for i, w in enumerate(words):
        if (i and w[0].isupper()) or len(w) < 2:
            continue
        print(folded[i], folded[i - 1] if i else ('^' if start else '-'), folded[i + 1] if i + 1 < len(words) else '-', w.lower(), sep='\t')
