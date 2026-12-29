"""Shared layout helpers: build a generate_vsdx.ps1 circuit spec from placed parts.

Coordinates are page inches, part (x, y) = centre of the master's bounding box.
Pin positions are computed here with the same geometry as pin_overrides.json, so
wires can be given explicit orthogonal corners.
"""
import json, os, re, subprocess, sys


def lit(text):
    """Mark net/pad-name tokens literal so the generator's markup leaves them upright."""
    return " ".join("~" + t if re.match(r"^\d*[A-Za-z]_", t) or re.match(r"^[A-Z]\d+$", t) else t
                    for t in text.split(" "))

HERE = os.path.dirname(os.path.abspath(__file__))
SKILL = os.path.expanduser(r"~\.claude\skills\schematic-figures")
GEN = SKILL + r"\scripts\generate_vsdx.ps1"
# beside the stencil (a figures folder) figures are saved here; run from the skill, under the current folder
FIG = HERE if os.path.exists(os.path.join(HERE, "ClaudeStencil.vssx")) else os.getcwd()

OV = json.load(open(SKILL + r"\references\pin_overrides.json",
                    encoding="utf-8"))["masters"]
BBOX = {"FDAmp": (0.4, 0.4), "MixerD": (0.3, 0.3), "DiffAmp": (0.4236, 0.3941), "DiffAmpM": (0.4236, 0.3941),
        "Amp": (0.25, 0.25)}

# (lead offset from centre, gate offset, body offset) for FET masters
FET = {"NMOS2": (0.12065, -0.12185, None), "PMOS2": (0.12065, -0.12185, None),
       "NMOS4": (0.0925, -0.15, 0.15), "PMOS4": (0.0925, -0.15, 0.15)}


def short(id_):
    """Netlist instance name -> figure designator (MM0/XM0 -> M0, RR3/XR3 -> R3, XC1 -> C1)."""
    if id_[:2] in ("MM", "XM", "RR", "XR", "XC", "DD", "XD", "XL", "XU", "XI"):
        return id_[1:]
    return id_


class Sch:
    def __init__(self, name, folder=None):
        self.name = name
        self.dir = os.path.join(FIG, folder or name)
        self.comps, self.juncs, self.wires, self.anns, self.groups = [], {}, [], [], []
        self.pins = {}

    # ------------------------------------------------------------------ parts
    def _c(self, **kw):
        c = {k: (round(v, 5) if isinstance(v, float) else v) for k, v in kw.items() if v is not None and v is not False}
        self.comps.append(c)
        return c

    def fet(self, id_, kind, lead, cy, flip=False, gate=None, body=False, label=True, lab_dy=0.0):
        m = ("NMOS" if kind == "n" else "PMOS") + ("4" if body else "2")
        lo, go, bo = FET[m]
        s = -1 if flip else 1
        self._c(id=id_, master=m, x=lead - s * lo, y=cy, flipX=flip)
        top, bot = ("drain", "source") if kind == "n" else ("source", "drain")
        self.pins[(id_, top)] = (lead, cy + 0.125)
        self.pins[(id_, bot)] = (lead, cy - 0.125)
        gx = lead - s * lo + s * go
        self.pins[(id_, "gate")] = (gx, cy)
        if body:
            self.pins[(id_, "body")] = (lead - s * lo + s * bo, cy)
        if gate:
            tw = 0.075 * len(gate) + 0.05
            self.ann(gx - s * (0.04 + tw / 2), cy, lit(gate), width=tw, align="right" if s > 0 else "left")
        if label:
            txt = short(id_) if label is True else label
            if body:
                self.ann(lead + s * 0.07, cy + 0.2 + lab_dy, txt, width=0.4, align="left" if s > 0 else "right")
            else:
                self.ann(lead + s * 0.22, cy + lab_dy, txt, width=0.4, align="left" if s > 0 else "right")

    def two(self, id_, master, x, y, angle, p1, p2, label, side, size=None):
        self._c(id=id_, master=master, x=x, y=y, angle=angle)
        self.pins[(id_, "1")] = p1
        self.pins[(id_, "2")] = p2
        if label:
            txt = short(id_) if label is True else label
            vert = abs(p1[0] - p2[0]) < 1e-6
            if vert:
                dx = 0.12 if side == "right" else -0.12
                self.ann(x + dx + (0.25 if side == "right" else -0.25), y, txt, width=0.5,
                         align="left" if side == "right" else "right", size=size)
            else:
                dy = 0.13 if side == "above" else -0.15
                self.ann(x, y + dy, txt, width=0.7, size=size)

    def res(self, id_, x, y, vert=True, label=True, side="right"):
        if vert:
            self.two(id_, "res", x, y, 90, (x, y - 0.125), (x, y + 0.125), label, side)
        else:
            self.two(id_, "res", x, y, 0, (x - 0.125, y), (x + 0.125, y), label, side if side != "right" else "above")

    def cap(self, id_, x, y, vert=True, label=True, side="right"):
        if vert:
            self.two(id_, "cap", x, y, 0, (x, y - 0.125), (x, y + 0.125), label, side)
        else:
            self.two(id_, "cap", x, y, 90, (x + 0.125, y), (x - 0.125, y), label, side if side != "right" else "above")

    def ind(self, id_, x, y, label=True, side="above"):
        self._c(id=id_, master="ind", x=x, y=y)
        self.pins[(id_, "1")] = (x + 0.1875, y - 0.0012)
        self.pins[(id_, "2")] = (x - 0.1875, y - 0.0051)
        if label:
            self.ann(x, y + (0.15 if side == "above" else -0.16), short(id_) if label is True else label, width=0.6)

    def diode(self, id_, x, y, up=True, label=True, side="right", filled=False):
        """Vertical diode; up=True puts the cathode on top."""
        self._c(id=id_, master="Diode2" if filled else "Diode", x=x, y=y, angle=0 if up else 180)
        a, k = ((x, y - 0.125), (x, y + 0.125)) if up else ((x, y + 0.125), (x, y - 0.125))
        self.pins[(id_, "anode")] = a
        self.pins[(id_, "cathode")] = k
        if label:
            self.ann(x + (0.33 if side == "right" else -0.33), y, short(id_) if label is True else label,
                     width=0.4, align="left" if side == "right" else "right")

    def gnd(self, ref, drop=0.12):
        x, y = self.pins[ref]
        gid = "G%d" % len(self.comps)
        self._c(id=gid, master="GND", x=x, y=y - drop - 0.0622)
        self.pins[(gid, "1")] = (x, y - drop)
        self.W(ref, (gid, "1"))

    def vdd(self, ref, text, rise=0.12):
        x, y = self.pins[ref]
        vid = "V%d" % len(self.comps)
        self._c(id=vid, master="VDD", x=x, y=y + rise + 0.0842)
        self.pins[(vid, "1")] = (x, y + rise)
        self.W((vid, "1"), ref)
        self.ann(x, y + rise + 0.25, text, width=0.8)

    def port(self, id_, x, y, left, text, tw=0.8):
        """Hollow terminal whose wire pin is (x, y); left=True puts the circle left of the pin."""
        self._c(id=id_, master="Node", x=x - 0.0053 if left else x + 0.0053, y=y, flipX=left)
        self.pins[(id_, "1")] = (x, y)
        circ = x - 0.03 if left else x + 0.03
        self.ann(circ + (-0.06 - tw / 2 if left else 0.06 + tw / 2), y, lit(text), width=tw,
                 align="right" if left else "left")

    def pad(self, id_, x, y, text=None, below=True):
        """Bond pad, pin at the top centre (x, y)."""
        self._c(id=id_, master="Pad", x=x, y=y - 0.075)
        self.pins[(id_, "1")] = (x, y)
        if text:
            self.ann(x, y - 0.24, text, width=1.4)

    def amp(self, id_, x, y, master="Amp", scale=1.0, label=None, ldy=0.0, flip=False):
        self._c(id=id_, master=master, x=x, y=y, scale=scale if scale != 1.0 else None, flipX=flip)
        k = scale
        if master == "Amp":
            P = {"out": (0.125, 0), "in": (-0.125, 0), "in_plus": (-0.125, 0.05), "in_minus": (-0.125, -0.05)}
            top = 0.125 * k
        else:
            hi, lo = (0.06545, -0.08455)
            P = {"out": (0.2118, -0.00955)}
            if master == "DiffAmp":
                P["in_plus"], P["in_minus"] = (-0.132, hi), (-0.132, lo)
            else:
                P["in_plus"], P["in_minus"] = (-0.132, lo), (-0.132, hi)
            top = 0.197 * k
        for n, (dx, dy) in P.items():
            self.pins[(id_, n)] = (x + (-dx if flip else dx) * k, y + dy * k)
        if label:
            self.ann(x - 0.02 * k, y + top + 0.1 + ldy, label, width=0.9)

    def sym(self, id_, master, x, y, scale=1.0, label=None, lx=0.0, ly=None, flip=False, extra=None, lsize=None):
        """Any master with verified pins, centred (x, y). extra = {name: (lx, ly, dir)} in the
        master's unscaled local frame adds pins (e.g. a reference input on a slanted edge)."""
        m = OV[master]
        pins = [dict(p) for p in m["pins"]] + [{"name": n, "x": a, "y": b, "dir": d} for n, (a, b, d) in (extra or {}).items()]
        w = max(p["x"] for p in m["pins"]) if master not in BBOX else BBOX[master][0]
        h = BBOX[master][1] if master in BBOX else max(p["y"] for p in m["pins"])
        for p in pins:
            dx = (p["x"] - w / 2) * scale
            self.pins[(id_, p["name"])] = (x - dx if flip else x + dx, y + (p["y"] - h / 2) * scale)
        c = self._c(id=id_, master=master, x=x, y=y, scale=scale if scale != 1.0 else None, flipX=flip)
        if extra:
            c["pins"] = pins
        if label:
            self.ann(x + lx, y + (h * scale / 2 + 0.12 if ly is None else ly), label, width=max(1.2, 0.085 * len(label)), size=lsize)

    def rcbias(self, id_, j, xc, xr, xp, port_text, tw=0.5, caps=True):
        """RC bias filter drawn as its circuit: shunt C to ground on the diode node j
        (if caps), then the series R (labelled with the instance) to a port."""
        y = self.P(j)[1]
        if caps:
            jc = self.J(id_ + "_J", xc, y)
            self.cap(id_ + "_C", xc, y - 0.22, label=False)
            self.W(j, jc); self.W(jc, (id_ + "_C", "2")); self.gnd((id_ + "_C", "1"), drop=0.06)
            j = jc
        self.res(id_, xr, y, vert=False, label=short(id_).replace("I", "I_"), side="above")
        self.W(j, (id_, "1"))
        self.port("P" + id_, xp, y, False, port_text, tw=tw)
        self.W((id_, "2"), ("P" + id_, "1"))

    def block(self, id_, x, y, w, h, pins, text=None, size=None):
        """Box centred (x, y); pins = {name: (side, offset)} with offset along the side
        measured from the box centre (+ = up/right)."""
        P = []
        for n, (side, off) in pins.items():
            if side == "left":
                lx, ly, d = 0.0, h / 2 + off, "left"
            elif side == "right":
                lx, ly, d = w, h / 2 + off, "right"
            elif side == "top":
                lx, ly, d = w / 2 + off, h, "up"
            else:
                lx, ly, d = w / 2 + off, 0.0, "down"
            P.append({"name": n, "x": round(lx, 5), "y": round(ly, 5), "dir": d})
            self.pins[(id_, n)] = (x - w / 2 + lx, y - h / 2 + ly)
        self._c(id=id_, master="Block", x=x, y=y, w=w, h=h)
        self.comps[-1]["pins"] = P
        if text:
            self.ann(x, y, text, width=w - 0.04, height=h - 0.04, size=size)

    # ------------------------------------------------------------------ wiring
    def J(self, id_, x, y):
        self.juncs[id_] = (x, y)
        self.pins[(id_, "")] = (x, y)
        return id_

    def P(self, ref):
        ref = ref if isinstance(ref, tuple) else (ref, "")
        return self.pins[ref]

    def W(self, a, b, via=None, ret=None):
        a = a if isinstance(a, tuple) else (a, "")
        b = b if isinstance(b, tuple) else (b, "")
        pa, pb = self.pins[a], self.pins[b]
        if via == "v":
            via = [[pa[0], pb[1]]]
        elif via == "h":
            via = [[pb[0], pa[1]]]
        if via and len(via) == 1 and (abs(pa[0] - pb[0]) < 1e-6 or abs(pa[1] - pb[1]) < 1e-6):
            via = None
        w = {"from": {"component": a[0], "pin": a[1]}, "to": {"component": b[0], "pin": b[1]}}
        if via:
            w["via"] = [[round(p[0], 5), round(p[1], 5)] for p in via]
        pts = [pa] + [tuple(p) for p in (via or [])] + [pb]
        if ret is None:
            ret = any(abs(p[0] - q[0]) + abs(p[1] - q[1]) > 0.6 for p, q in zip(pts, pts[1:]))
        if ret:
            w["return"] = True
        self.wires.append(w)

    def chain(self, *refs):
        for a, b in zip(refs, refs[1:]):
            self.W(a, b)

    def diode_conn(self, dev, j, flip=False, dx=0.11):
        """Gate of `dev` tied to junction j (diode connection)."""
        g = self.pins[(dev, "gate")]
        jy = self.P(j)[1]
        gx = g[0] + (dx if flip else -dx)
        self.W((dev, "gate"), j, via=[[gx, g[1]], [gx, jy]])

    # ------------------------------------------------------------------ text
    def ann(self, x, y, text, width=0.5, height=0.16, align="center", size=None):
        a = {"x": round(x, 5), "y": round(y, 5), "text": text, "width": round(width, 5),
             "height": round(height, 5), "align": align}
        if size:
            a["size"] = size
        self.anns.append(a)

    def N(self, x, y, text, side="right", dy=0.0, w=0.7):
        self.ann(x + (0.04 + w / 2 if side == "right" else -0.04 - w / 2), y + dy, lit(text),
                 width=w, align="left" if side == "right" else "right")

    def group(self, x0, y0, x1, y1, label, corner="topleft"):
        self.groups.append({"x0": x0, "y0": y0, "x1": x1, "y1": y1, "label": label, "corner": corner})

    # ------------------------------------------------------------------ output
    def emit(self, run=True):
        os.makedirs(self.dir, exist_ok=True)
        cnt = {}
        for w in self.wires:
            for e in ("from", "to"):
                cnt[w[e]["component"]] = cnt.get(w[e]["component"], 0) + 1
        bad = [j for j in self.juncs if cnt.get(j, 0) < 3]
        if bad:
            print("WARNING junctions with <3 ends:", bad)
        spec = {
            "outputPath": os.path.join(self.dir, self.name + ".vsdx"),
            "components": self.comps,
            "junctions": [{"id": k, "x": round(v[0], 5), "y": round(v[1], 5)} for k, v in self.juncs.items()],
            "wires": self.wires,
            "annotations": self.anns,
            "groups": self.groups,
        }
        sp = os.path.join(self.dir, self.name + "_spec.json")
        json.dump(spec, open(sp, "w", encoding="utf-8"), indent=1, ensure_ascii=False)
        if not run:
            return
        env = dict(os.environ)
        env["PATH"] = os.path.dirname(sys.executable) + os.pathsep + env.get("PATH", "")
        r = subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", GEN, "-SpecPath", sp],
                           capture_output=True, text=True, env=env)
        out = r.stdout + r.stderr
        keep = [l for l in out.splitlines() if l.strip()]
        print("\n".join(keep[-40:]))
        pdf = os.path.join(self.dir, self.name + ".pdf")
        if os.path.exists(pdf):
            import pymupdf as fitz
            d = fitz.open(pdf)
            pg = d[0]
            pix = pg.get_pixmap(dpi=200)
            png = os.path.join(os.environ.get("SCR", self.dir), self.name + "_preview.png")
            pix.save(png)
            print("preview:", png)


def _rail(self, y, x0, refs, label, pid, tw=0.8):
    """Horizontal supply rail at y from a left port at x0, tapping each ref (pin directly
    above/below the rail) with a vertical drop; the last tap takes the corner."""
    refs = sorted(refs, key=lambda r: self.pins[r if isinstance(r, tuple) else (r, "")][0])
    self.port(pid, x0, y, True, label, tw=tw)
    prev = (pid, "1")
    for i, ref in enumerate(refs):
        x = self.P(ref)[0]
        if i == len(refs) - 1:
            self.W(prev, ref, via="h")
        else:
            jid = self.J("%s_%d" % (pid, i), x, y)
            self.W(prev, jid)
            self.W(jid, ref)
            prev = jid


Sch.rail = _rail
