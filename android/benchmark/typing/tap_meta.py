"""Usage: tap_meta.py held-out/en.tsv.gz META.json. Estimates polish_set.py's meta (per-letter offsets, per-row spread, space mean/spread, space
omission) from the English held-out taps: rows whose tap count equals the reference's letters
plus spaces plus the final space, so tap i is reference char i."""
import gzip, json, statistics as st, sys
ROW_Y = [66.5, 122.5, 178.5]; ROWS = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]; PITCH = 39.5
SPACE = (64.76, 212.0, 238.34, 45.0)
centre = {c: (201 + (i - (len(r) - 1) / 2) * PITCH, ROW_Y[n], n) for n, r in enumerate(ROWS) for i, c in enumerate(r)}
dx = {c: [] for c in centre}; dy = {c: [] for c in centre}; sx = []; sy = []
spaces = omitted = 0
for line in gzip.open(sys.argv[1], "rt", encoding="utf-8"):
    _, _, ref, typed, pts = line.rstrip("\n").split("\t")
    taps = [tuple(map(float, p.split(","))) for p in pts.split(" ")]
    text = ref.lower() + " "
    n_sp = text.count(" ")
    spaces += n_sp - 1
    if len(taps) != len(text):
        omitted += len(text) - len(taps)
        continue
    for ch, (x, y) in zip(text, taps):
        if ch == " ":
            sx.append(x); sy.append(y)
        elif ch in centre:
            cx, cy, _ = centre[ch]; dx[ch].append(x - cx); dy[ch].append(y - cy)
offsets = {c: [st.mean(dx[c]), st.mean(dy[c])] for c in centre if len(dx[c]) > 20}
row_sd = {}
for r, letters in enumerate(ROWS):
    rx = [v - offsets[c][0] for c in letters if c in offsets for v in dx[c]]
    ry = [v - offsets[c][1] for c in letters if c in offsets for v in dy[c]]
    row_sd[r] = [st.pstdev(rx), st.pstdev(ry)]
meta = dict(offsets=offsets, row_sd=row_sd, space=[st.mean(sx), st.mean(sy), st.pstdev(sx), st.pstdev(sy)],
            space_omit=omitted / spaces)
json.dump({"meta": meta}, open(sys.argv[2], "w"), indent=1)
print(json.dumps(meta["row_sd"]), meta["space"], meta["space_omit"], len(offsets))
