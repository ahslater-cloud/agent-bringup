import os, re, sys

# Stock symbols, then any LTSpiceModels (or LTSpice\LTSpiceModels) folder beside or above the .asc
SYMDIRS = [os.path.expandvars(r"%LOCALAPPDATA%\LTspice\lib\sym")]
_d = os.path.dirname(os.path.abspath(sys.argv[1])) if len(sys.argv) > 1 else os.getcwd()
while True:
    SYMDIRS += [os.path.join(_d, "LTSpiceModels"), os.path.join(_d, "LTSpice", "LTSpiceModels")]
    if os.path.dirname(_d) == _d: break
    _d = os.path.dirname(_d)

XF = {
    'R0':   lambda x, y: (x, y),
    'R90':  lambda x, y: (-y, x),
    'R180': lambda x, y: (-x, -y),
    'R270': lambda x, y: (y, -x),
    'M0':   lambda x, y: (-x, y),
    'M90':  lambda x, y: (y, x),
    'M180': lambda x, y: (x, -y),
    'M270': lambda x, y: (-y, -x),
}


def find_asy(name):
    name = re.split(r'[\\/]+', name)[-1]   # 'OpAmps\\LT1012' -> 'LT1012'
    for d in SYMDIRS:
        for root, _, files in os.walk(d):
            for f in files:
                if f.lower() == name.lower() + '.asy':
                    return os.path.join(root, f)
    return None


# WINDOW <n> selects which SYMATTR field LTSpice renders at that position.
WINDOW_FIELD = {0: 'InstName', 3: 'Value', 38: 'SpiceLine', 39: 'SpiceLine2', 123: 'Value2'}

# LTSpice draws schematic text at roughly 8 coordinate units of line height per
# unit of the WINDOW/TEXT size multiplier. Character width is estimated a little
# wide on purpose so the boxes stay conservative: a false overlap report costs a
# glance, a missed one ships.
LINE_H_PER_SIZE = 8
CHAR_W_PER_SIZE = 5

# Justification is stored in symbol space, so it must be remapped when the
# instance is rotated or mirrored. Center survives every transform unchanged,
# which is why it is the safe justification for a hand-placed WINDOW override.
FLIP_LR = {'Left': 'Right', 'Right': 'Left', 'VLeft': 'VRight', 'VRight': 'VLeft'}
FLIP_TB = {'Top': 'Bottom', 'Bottom': 'Top', 'VTop': 'VBottom', 'VBottom': 'VTop'}


def load_asy(name):
    p = find_asy(name)
    if not p:
        raise SystemExit("MISSING SYMBOL FILE: %s.asy" % name)
    pins, xs, ys, wins = [], [], [], {}
    lines = open(p, errors='replace').read().splitlines()
    for i, l in enumerate(lines):
        t = l.split()
        if not t:
            continue
        if t[0] == 'WINDOW' and len(t) >= 6:
            wins[int(t[1])] = (int(t[2]), int(t[3]), t[4], int(t[5]))
        elif t[0] == 'PIN':
            order = None
            for l2 in lines[i + 1:i + 4]:
                m = re.match(r'PINATTR SpiceOrder (\d+)', l2)
                if m:
                    order = int(m.group(1))
            pins.append((order, int(t[1]), int(t[2])))
        elif t[0] in ('LINE', 'RECTANGLE', 'CIRCLE', 'ARC'):
            nums = [int(v) for v in t[2:] if re.fullmatch(r'-?\d+', v)]
            xs += nums[0::2]
            ys += nums[1::2]
    pins.sort()
    return {'path': p, 'pins': pins, 'wins': wins,
            'box': (min(xs), min(ys), max(xs), max(ys))}


def label_boxes(name, sym, asy):
    """Rectangles for every text label this symbol instance renders.

    Returns (boxes, approx_fields). A WINDOW in the .asc overrides the .asy
    default for the same field; size 0 means the field is hidden.
    """
    rot = sym['rot']
    f = XF[rot]
    boxes, approx = [], []
    wins = dict(asy['wins'])
    wins.update(sym['win'])
    for n, (wx, wy, just, size) in sorted(wins.items()):
        field = WINDOW_FIELD.get(n)
        if field is None or size == 0:
            continue
        text = sym['attr'].get(field)
        if not text:
            continue
        dx, dy = f(wx, wy)
        ax, ay = sym['x'] + dx, sym['y'] + dy
        w = CHAR_W_PER_SIZE * size * len(text)
        h = LINE_H_PER_SIZE * size
        j = just
        if rot in ('R180', 'M180'):
            j = FLIP_TB.get(j, j)
        if rot in ('R180', 'M0'):
            j = FLIP_LR.get(j, j)
        is_approx = rot in ('R90', 'R270', 'M90', 'M270') and j != 'Center'
        if is_approx:
            # Rotation remaps Left/Right/Top/Bottom in ways that depend on
            # LTSpice's own text-orientation rules, so fall back to a box that
            # is a guaranteed superset of every possible justification.
            box = (ax - w, ay - h, ax + w, ay + h)
            approx.append(field)
        elif j == 'Left':
            box = (ax, ay - h / 2, ax + w, ay + h / 2)
        elif j == 'Right':
            box = (ax - w, ay - h / 2, ax, ay + h / 2)
        elif j == 'Top':
            box = (ax - w / 2, ay, ax + w / 2, ay + h)
        elif j == 'Bottom':
            box = (ax - w / 2, ay - h, ax + w / 2, ay)
        elif j in ('VLeft', 'VRight', 'VTop', 'VBottom'):
            box = (ax - h / 2, ay - w / 2, ax + h / 2, ay + w / 2)
        else:  # Center, and anything unrecognised
            box = (ax - w / 2, ay - h / 2, ax + w / 2, ay + h / 2)
        boxes.append({'sym': name, 'field': field, 'text': text,
                      'box': box, 'approx': is_approx})
    return boxes, approx


def parse_asc(path):
    wires, flags, syms, texts = [], [], [], []
    cur = None
    for l in open(path, errors='replace').read().splitlines():
        t = l.split()
        if not t:
            continue
        if t[0] == 'WIRE':
            wires.append(tuple(int(v) for v in t[1:5]))
        elif t[0] == 'FLAG':
            flags.append((int(t[1]), int(t[2]), t[3]))
        elif t[0] == 'SYMBOL':
            cur = {'lib': t[1], 'x': int(t[2]), 'y': int(t[3]), 'rot': t[4],
                   'attr': {}, 'win': {}}
            syms.append(cur)
        elif t[0] == 'SYMATTR' and cur is not None:
            cur['attr'][t[1]] = ' '.join(t[2:])
        elif t[0] == 'WINDOW' and cur is not None and len(t) >= 6:
            cur['win'][int(t[1])] = (int(t[2]), int(t[3]), t[4], int(t[5]))
        elif t[0] == 'TEXT':
            texts.append((int(t[1]), int(t[2]), ' '.join(t[4:])))
    return wires, flags, syms, texts


class UF:
    def __init__(self):
        self.p = {}

    def find(self, a):
        self.p.setdefault(a, a)
        while self.p[a] != a:
            self.p[a] = self.p[self.p[a]]
            a = self.p[a]
        return a

    def union(self, a, b):
        self.p[self.find(a)] = self.find(b)


def on_seg(px, py, x1, y1, x2, y2):
    if x1 == x2:
        return px == x1 and min(y1, y2) <= py <= max(y1, y2)
    if y1 == y2:
        return py == y1 and min(x1, x2) <= px <= max(x1, x2)
    return False


def overlaps(x1, y1, x2, y2, rx1, ry1, rx2, ry2):
    return not (max(x1, x2) < rx1 or min(x1, x2) > rx2 or
                max(y1, y2) < ry1 or min(y1, y2) > ry2)


def cir_nets(path):
    out = {}
    for l in open(path, errors='replace'):
        l = l.strip()
        if not l or l[0] in '*.':
            continue
        t = l.split()
        nm = t[0]
        if nm[0].upper() in 'RCLVIBD':
            out[nm] = t[1:3]
        elif nm[0].upper() in 'SEG':
            out[nm] = t[1:5]  # A B ctrl+ ctrl-
        elif nm[0].upper() == 'Q':
            out[nm] = t[1:4]  # C B E; an optional substrate node is not a symbol pin
        elif nm[0].upper() == 'A':
            out[nm] = {i + 1: v for i, v in enumerate(t[1:9])}  # by SpiceOrder; symbols may skip orders
        elif nm[0].upper() == 'X':
            rest = t[1:]
            low = [r.lower() for r in rest]
            if 'params:' in low:
                rest = rest[:low.index('params:')]
            out[nm] = rest[:-1]
    return out


def main(asc, cir):
    wires, flags, syms, texts = parse_asc(asc)
    errs, notes = [], []

    for w in wires:
        if any(v % 16 for v in w):
            errs.append("WIRE off grid: %s" % (w,))
    for f in flags:
        if f[0] % 16 or f[1] % 16:
            errs.append("FLAG off grid: %s" % (f,))
    for s in syms:
        if s['x'] % 16 or s['y'] % 16:
            errs.append("SYMBOL off grid: %s at (%d,%d)" % (s['lib'], s['x'], s['y']))

    info = {}
    for s in syms:
        a = load_asy(s['lib'])
        f = XF[s['rot']]
        pins = [(o, s['x'] + f(px, py)[0], s['y'] + f(px, py)[1]) for o, px, py in a['pins']]
        bx1, by1, bx2, by2 = a['box']
        cs = [f(bx1, by1), f(bx2, by1), f(bx1, by2), f(bx2, by2)]
        box = (s['x'] + min(c[0] for c in cs), s['y'] + min(c[1] for c in cs),
               s['x'] + max(c[0] for c in cs), s['y'] + max(c[1] for c in cs))
        name = s['attr'].get('InstName', '?' + s['lib'])
        info[name] = {'sym': s, 'pins': pins, 'box': box, 'asy': a}
        for o, x, y in pins:
            if x % 16 or y % 16:
                errs.append("%s pin %s lands off grid at (%d,%d)" % (name, o, x, y))

    pinpts = {}
    for n, d in info.items():
        for o, x, y in d['pins']:
            pinpts.setdefault((x, y), []).append((n, o))

    endcount = {}
    for x1, y1, x2, y2 in wires:
        endcount[(x1, y1)] = endcount.get((x1, y1), 0) + 1
        endcount[(x2, y2)] = endcount.get((x2, y2), 0) + 1

    for pt, owners in pinpts.items():
        c = endcount.get(pt, 0)
        fl = [f for f in flags if (f[0], f[1]) == pt]
        if c == 0 and not fl:
            errs.append("pin %s at %s has no wire and no flag" % (owners, pt))
        elif c > 1:
            errs.append("pin %s at %s has %d wires ending on it (rule: one)" % (owners, pt, c))

    for fx, fy, nm in flags:
        if (fx, fy) not in endcount and (fx, fy) not in pinpts:
            errs.append("FLAG %s at (%d,%d) sits on no wire endpoint or pin" % (nm, fx, fy))

    uf = UF()
    for x1, y1, x2, y2 in wires:
        uf.union((x1, y1), (x2, y2))
    pts = set(endcount) | set(pinpts) | {(f[0], f[1]) for f in flags}
    for p in pts:
        for w in wires:
            if on_seg(p[0], p[1], *w):
                uf.union(p, (w[0], w[1]))

    names = {}
    for fx, fy, nm in flags:
        r = uf.find((fx, fy))
        if r in names and names[r] != nm:
            errs.append("net shorted: flags %s and %s land on one net" % (names[r], nm))
        names[r] = nm

    def netof(pt):
        r = uf.find(pt)
        return names.get(r, 'N_%d_%d' % r)

    PAD = 160
    netsets = {n: {netof((x, y)) for o, x, y in d['pins']} for n, d in info.items()}
    for w in wires:
        wnet = netof((w[0], w[1]))
        for n, d in info.items():
            bx1, by1, bx2, by2 = d['box']
            own = {(x, y) for o, x, y in d['pins']}
            # A pin lead necessarily touches its own symbol's outline where it
            # meets the pin, so only flag a wire that actually penetrates the
            # body interior and does not terminate on one of that symbol's pins.
            touches_own_pin = (w[0], w[1]) in own or (w[2], w[3]) in own
            if not touches_own_pin and overlaps(w[0], w[1], w[2], w[3],
                                                bx1 + 1, by1 + 1, bx2 - 1, by2 - 1):
                errs.append("WIRE %s crosses %s's drawn body %s" % (w, n, d['box']))
            elif overlaps(w[0], w[1], w[2], w[3], bx1 - PAD, by1 - PAD, bx2 + PAD, by2 + PAD):
                if wnet in netsets[n]:
                    notes.append("WIRE %s in %s keep-out, same net (%s)" % (w, n, wnet))
                else:
                    errs.append("CLEARANCE: WIRE %s within %d of %s (net %s vs %s)"
                                % (w, PAD, n, wnet, sorted(netsets[n])))

    # --- label overlap ---------------------------------------------------
    # A symbol's rendered text (its InstName reference designator, its Value,
    # its SpiceLine) must not collide with any other rendered label or with any
    # symbol's drawn body. Two labels printed on top of each other are
    # unreadable, and unlike a mis-routed wire this is invisible in the .asc
    # source - the coordinates look perfectly reasonable until it is opened.
    GAP = 4  # treat near-touching as colliding; labels need visible separation
    labels, approx_syms = [], {}
    for n, d in sorted(info.items()):
        bs, ap = label_boxes(n, d['sym'], d['asy'])
        labels += bs
        if ap:
            approx_syms[n] = (d['sym']['rot'], ap)

    def boxes_hit(a, b, gap=0):
        return not (a[2] + gap <= b[0] or b[2] + gap <= a[0] or
                    a[3] + gap <= b[1] or b[3] + gap <= a[1])

    def fmt(l):
        return '%s %s "%s" at (%g,%g)-(%g,%g)%s' % (
            l['sym'], l['field'], l['text'], l['box'][0], l['box'][1],
            l['box'][2], l['box'][3], ' [approx]' if l['approx'] else '')

    for i in range(len(labels)):
        for j in range(i + 1, len(labels)):
            a, b = labels[i], labels[j]
            if boxes_hit(a['box'], b['box'], GAP):
                where = "within %s" % a['sym'] if a['sym'] == b['sym'] else "between symbols"
                errs.append("LABEL OVERLAP (%s): %s  vs  %s" % (where, fmt(a), fmt(b)))

    for l in labels:
        for n, d in info.items():
            if n == l['sym']:
                continue  # a symbol's own labels are placed relative to its body
            if boxes_hit(l['box'], d['box'], GAP):
                errs.append("LABEL OVER BODY: %s  sits on %s's body %s" % (fmt(l), n, d['box']))

    if approx_syms:
        for n, (rot, fields) in sorted(approx_syms.items()):
            notes.append("%s is %s with non-Center justified %s - label box is a "
                         "conservative superset; use Center justification in a WINDOW "
                         "override to make it exact" % (n, rot, "/".join(fields)))

    for tx, ty, body in texts:
        for w in wires:
            if overlaps(w[0], w[1], w[2], w[3], tx - PAD, ty - PAD, tx + PAD + 8 * len(body), ty + PAD):
                errs.append("TEXT at (%d,%d) within %d of WIRE %s" % (tx, ty, PAD, w))
                break

    cn = cir_nets(cir)
    an = {n: [netof((x, y)) for o, x, y in sorted(d['pins'])] for n, d in info.items()}
    mapping = {}
    for n in sorted(set(an) | set(cn)):
        if n not in an:
            errs.append("component %s in .cir but missing from .asc" % n)
            continue
        if n not in cn:
            errs.append("component %s in .asc but missing from .cir" % n)
            continue
        if isinstance(cn[n], dict):  # A-device: match each drawn pin to its SpiceOrder slot
            pairs = [(netof((x, y)), cn[n][o]) for o, x, y in sorted(info[n]['pins'])]
        elif len(an[n]) != len(cn[n]):
            errs.append("%s has %d pins in .asc, %d nodes in .cir" % (n, len(an[n]), len(cn[n])))
            continue
        else:
            pairs = list(zip(an[n], cn[n]))
        for a, c in pairs:
            if a in mapping and mapping[a] != c:
                errs.append("TOPOLOGY MISMATCH at %s: .asc net %s -> both %s and %s"
                            % (n, a, mapping[a], c))
            mapping[a] = c
    rev = {}
    for a, c in sorted(mapping.items()):
        if c in rev:
            errs.append("TOPOLOGY MISMATCH: .cir node %s reached by two .asc nets %s and %s"
                        % (c, rev[c], a))
        rev[c] = a

    print("symbols: " + ", ".join("%s(%s %s)" % (n, info[n]['sym']['lib'], info[n]['sym']['rot'])
                                  for n in sorted(info)))
    print()
    print("connectivity derived from the .asc (pin order = SpiceOrder):")
    for n in sorted(an):
        print("   %-7s %s" % (n, " ".join(an[n])))
    print()
    print(".asc net -> .cir node:")
    for a, c in sorted(mapping.items(), key=lambda kv: kv[1]):
        print("   %-10s -> %s" % (a, c))
    print()
    if notes:
        print("NOTES (%d) - routing inside a keep-out that is on that symbol's own net:" % len(notes))
        for x in notes:
            print("   " + x)
        print()
    if errs:
        print("ERRORS (%d):" % len(errs))
        for x in errs:
            print("   " + x)
        sys.exit(1)
    print("PASS: grid, pin wiring, body/clearance, and .asc-vs-.cir topology all check out.")


main(sys.argv[1], sys.argv[2])
