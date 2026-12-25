"""English words of en.hextm with their unigram cost (nats), and en.valid's: what the keyboard's English knows."""
import struct, sys
def model(path):
    d = open(path, 'rb').read()
    assert d[:4] == b'HXTM'
    ver, nw, nk, nb, ns = struct.unpack_from('<IIIII', d, 4)
    at = 24 + 4
    chars = {}
    for i in range(ns):
        cp, code, base, _ = struct.unpack_from('<IBBH', d, at + 8 * i)
        chars[code] = chr(cp)
    at += 8 * ns
    offs = struct.unpack_from(f'<{nw + 1}I', d, at); at += 4 * (nw + 1)
    costs = d[at:at + nw]; at += nw; at += -at % 4
    at += 4 * (nw + 1) + 4 * nk + nk
    blob = d[at:at + nb]
    return {''.join(chars[b] for b in blob[offs[i]:offs[i + 1]]): costs[i] / 8 for i in range(nw)}
if __name__ == '__main__':
    m = model(sys.argv[1]); print(len(m), list(m.items())[:5], m.get('the'), m.get('tie'), m.get('as'), m.get('is'), m.get('hot'))
