"""cases.py SENTENCES [--no-start] [--end] > cases.tsv: one case a word (plain, previous, next, wanted)."""
import sys
sys.path.insert(0, '/tmp/rosim')
import sim3
for plain, previous, nxt, want, _ in sim3.cases(sys.argv[1], '--no-start' not in sys.argv, '--end' in sys.argv):
    print(plain, previous or '-', nxt or '-', want, sep='\t')
