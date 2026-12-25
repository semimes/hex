"""tune.py FULL [name=value ...]: prune FULL with the builder (constants overridden), then score the
list on the development sentences. Chooser constants: margin, weight, form_weight (sim3)."""
import importlib.util, os, sys, tempfile
sys.path.insert(0, '/tmp/rosim')
import sim3
spec = importlib.util.spec_from_file_location('b', '/home/user/workspace/repo/ios/scripts/build-romanian-diacritics.py')
b = importlib.util.module_from_spec(spec); spec.loader.exec_module(b)
DEV = '/tmp/rosim/set2/ro-dev2.txt'


def run(full, **kw):
    for k, v in kw.items():
        if k.upper() in vars(b):
            setattr(b, k.upper(), v)
    sim3.MARGIN = kw.get('margin', 0.5); sim3.WEIGHT = kw.get('weight', 2.0); sim3.FORM_WEIGHT = kw.get('form_weight', 10.0)
    b.CONTEXT_WEIGHT = sim3.WEIGHT
    out = tempfile.mktemp(suffix='.diacritics')
    err = sys.stderr; sys.stderr = open(os.devnull, 'w')
    try:
        b.prune(full, out)
    finally:
        sys.stderr = err
    size = os.path.getsize(out)
    sim3.CACHE.clear()
    t = sim3.load(out)
    os.remove(out)
    res = []
    for start, end, both in ((True, False, True), (True, True, True), (True, False, False)):
        st, _ = sim3.evaluate(t, DEV, start=start, end=end, both=both, margin=sim3.MARGIN)
        res.append(st)
    a, e, s = res
    name = ' '.join(f'{k}={v}' for k, v in kw.items()) or 'defaults'
    print(f"{name:44s} {size/1e6:5.2f} MB | both sides {a['wrong']:4d} (missed {a['missed']:3d} wrong {a['wrong mark']:3d} added {a['added']:3d}) "
          f"| +end {e['wrong']:4d} (added {e['added']:3d}) | at space {s['wrong']:4d} (added {s['added']:3d})", flush=True)


if __name__ == '__main__':
    full = sys.argv[1]
    kw = {}
    for arg in sys.argv[2:]:
        k, v = arg.split('=')
        kw[k] = float(v) if '.' in v else int(v)
    run(full, **kw)
