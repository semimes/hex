"""Hyphenated forms ("să-mi", "într-o", "uită-te") typed without marks: what the keyboard leaves now
(only the part after the last hyphen is a word space finishes) against each earlier part also chosen,
with its neighbours in the form as the words around it.
  sim4.py LIST SENTENCES [--new-chooser]    (sim.py is dev's chooser, sim3.py this branch's)"""
import collections, re, sys
sys.path.insert(0, '/tmp/rosim')
import sim, sim3

L = 'A-Za-zăâîșțĂÂÎȘȚ'
FORM = re.compile(f'^[{L}]+(?:-[{L}]+)+$')
WORDRE = re.compile(f'^[{L}]+$')
FOLD = sim.FOLD


def chunks(text):
    """(core, leading, trailing) for each space-separated chunk: its letters and hyphens, and the marks around."""
    for raw in text.split():
        m = re.match(rf'^([^{L}]*)(.*?)([^{L}]*)$', raw)
        yield m.group(2), m.group(1), m.group(3)


def evaluate(table, path, new_chooser=False):
    choose = (lambda p, a, b: sim3.choice(table, p, a, b)) if new_chooser else (lambda p, a, b: sim.choice(table, p, a, b))
    stats = collections.Counter(); errors = collections.Counter(); fixed = collections.Counter(); broke = collections.Counter()
    for line in open(path, encoding='utf-8'):
        cs = list(chunks(line.strip()))
        for i, (core, lead, trail) in enumerate(cs):
            if not FORM.match(core):
                continue
            parts = core.split('-')
            if any(p[0].isupper() for p in parts[1:]) or (i and parts[0][0].isupper()):
                continue  # names
            want = [p.lower() for p in parts]
            typed = [p.translate(FOLD) for p in want]
            # The word before the form, when only a space parts them; the word after likewise.
            before = cs[i - 1][0].lower().translate(FOLD) if i and not cs[i - 1][2] and not lead and WORDRE.match(cs[i - 1][0]) else None
            after = cs[i + 1][0].lower().translate(FOLD) if i + 1 < len(cs) and not trail and not cs[i + 1][1] and WORDRE.match(cs[i + 1][0]) else None
            # Now: the last part alone, with no word before it (a hyphen is no space).
            last = choose(typed[-1], None, after) if len(typed[-1]) >= 2 else typed[-1]
            now = typed[:-1] + [last]
            new = list(now)
            for k in range(len(parts) - 2, -1, -1):
                if len(typed[k]) >= 2:
                    new[k] = choose(typed[k], typed[k - 1] if k else before, new[k + 1].translate(FOLD))
            stats['forms'] += 1
            stats['now right'] += now == want
            stats['new right'] += new == want
            for k in range(len(parts) - 1):
                marked = want[k] != typed[k]
                stats['earlier parts'] += 1
                stats['earlier parts with marks'] += marked
                if marked and new[k] == want[k]:
                    stats['marks restored'] += 1; fixed[want[k]] += 1
                elif marked:
                    stats['marks still missing or wrong'] += 1; errors[(want[k], new[k], core)] += 1
                elif new[k] != want[k]:
                    stats['plain parts given marks'] += 1; broke[(want[k], new[k], core)] += 1
    return stats, fixed, errors, broke


if __name__ == '__main__':
    new_chooser = '--new-chooser' in sys.argv
    table = (sim3 if new_chooser else sim).load(sys.argv[1])
    stats, fixed, errors, broke = evaluate(table, sys.argv[2], new_chooser)
    for k, v in stats.items():
        print(f'{k}: {v}')
    print('restored:', fixed.most_common(14))
    print('still wrong:', [(f'{w}->{g} ({c})', n) for (w, g, c), n in errors.most_common(12)])
    print('plain given marks:', [(f'{w}->{g} ({c})', n) for (w, g, c), n in broke.most_common(14)])
