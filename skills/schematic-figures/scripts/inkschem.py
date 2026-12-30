"""Inkscape schematic helper: places ClaudeSymbols.svg symbols by pin, draws orthogonal wires,
Razavi-style labels, and exports SVG/PDF/PNG. Units pt, y down. Wires 1 pt, drawn parts 1.5 pt."""
import json, math, os, pathlib, shutil, subprocess, xml.etree.ElementTree as ET

HERE = pathlib.Path(__file__).resolve().parent
LOCAL = (HERE / "ClaudeSymbols.svg").exists()          # library beside this file: a figures folder, save there
FIG = HERE if LOCAL else pathlib.Path.cwd()            # else (run from the skill) save under the current folder
LIB = (HERE if LOCAL else HERE.parent / "assets") / "ClaudeSymbols.svg"
INK = next((p for p in (os.environ.get("INKSCAPE"), r"C:\Program Files\Inkscape\bin\inkscape.com",
                        r"C:\Program Files\Inkscape\inkscape.com", shutil.which("inkscape"))
           if p and pathlib.Path(p).exists()), None)
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
SVGNS = "http://www.w3.org/2000/svg"
WIRE, SYM, FS = 1.0, 1.5, 8.5
P = 9.5                                                # line pitch of a designator-over-value label
ET.register_namespace("", SVGNS); ET.register_namespace("xlink", "http://www.w3.org/1999/xlink")
_LIB = {s.get("id"): s for s in ET.parse(LIB).getroot().iter(f"{{{SVGNS}}}symbol")}


def _style(w=SYM, fill="none"):
    return f"fill:{fill};stroke:#000;stroke-width:{w};stroke-linecap:round;stroke-linejoin:round"


class Sch:
    def __init__(self, name, folder=None):
        self.name, self.dir = name, FIG / (folder or name)
        self.used, self.parts, self.wires, self.dots, self.labels = set(), [], [], [], []
        self.bodies, self.segs = [], []   # for check(): (name, bbox, {pin: (xy, outward dir)}), wire segments

    # ---- library symbols ----
    def place(self, sym, name, x, y, pin=None, rot=0, flip=False):
        """Insert symbol `sym` so that `pin` (default: top-left corner) lands on (x, y).
        rot in degrees clockwise, flip mirrors left-right before rotating. Returns {pin: (x, y)}."""
        s = _LIB[sym]
        vb = [float(v) for v in s.get("viewBox").split()]
        w, h = vb[2], vb[3]
        c, sn = round(math.cos(math.radians(rot))), round(math.sin(math.radians(rot)))
        def loc(px, py):
            px = w - px if flip else px
            return (c * px - sn * py, sn * px + c * py)
        pd = json.loads(s.get("data-pins"))
        pins = {p["name"]: (p["x"], p["y"]) for p in pd}
        ax, ay = loc(*pins[pin]) if pin else (0, 0)
        tx, ty = x - ax, y - ay
        self.used.add(sym)
        tr = f"translate({tx:g},{ty:g}) rotate({rot})" + (f" matrix(-1,0,0,1,{w:g},0)" if flip else "")
        self.parts.append(f'<use href="#{sym}" xlink:href="#{sym}" width="{w:g}" height="{h:g}" transform="{tr}" '
                          f'inkscape:label="{name}" id="{name}"/>')
        out = {}
        for k, (px, py) in pins.items():
            lx, ly = loc(px, py)
            out[k] = (round(tx + lx, 3), round(ty + ly, 3))
        unit = {"left": (-1, 0), "right": (1, 0), "up": (0, -1), "down": (0, 1)}
        dirs = {}
        for p in pd:
            ux, uy = unit.get(p.get("dir"), (0, 0))
            ux = -ux if flip else ux
            dirs[p["name"]] = (out[p["name"]], (c * ux - sn * uy, sn * ux + c * uy))
        xs, ys = zip(*[loc(a, b) for a in (0, w) for b in (0, h)])
        self.bodies.append((name, (tx + min(xs), ty + min(ys), tx + max(xs), ty + max(ys)), dirs))
        return out

    # ---- primitives (parts not in the library) ----
    def path(self, name, d, w=SYM, fill="none"):
        self.parts.append(f'<path inkscape:label="{name}" id="{name}" d="{d}" style="{_style(w, fill)}"/>')

    def fda(self, name, x, y):
        """Fully differential amp, in_plus at (x, y); pins 10.8 apart like DiffAmp. Top output is out_minus."""
        yc, d = y + 5.4, 5.4
        xs = x + 5 + 30 * (1 - d / 14)                     # where the output rows meet the slopes
        g = (f'<path d="M{x+5:g},{yc-14:g} L{x+35:g},{yc:g} L{x+5:g},{yc+14:g} Z" style="{_style()}"/>'
             f'<path d="M{x:g},{y:g} H{x+5:g} M{x:g},{y+10.8:g} H{x+5:g} M{xs:g},{y:g} H{x+40:g} '
             f'M{xs:g},{y+10.8:g} H{x+40:g}" style="{_style(WIRE)}"/>')
        t = lambda tx, ty, c, fs=9: (f'<text x="{tx:g}" y="{ty:g}" style="font-family:Arial;font-weight:bold;'
                                     f'font-size:{fs}px;text-anchor:middle">{c}</text>')
        g += t(x + 10, y + 3.2, "+") + t(x + 10, y + 14, "−") + t(x + 36, y - 2.5, "−", 8) + t(x + 36, y + 19.5, "+", 8)
        self.raw(name, g)
        pins = {"in_plus": (x, y), "in_minus": (x, y + 10.8), "out_minus": (x + 40, y), "out_plus": (x + 40, y + 10.8)}
        dirs = {k: (v, (-1, 0) if k.startswith("in") else (1, 0)) for k, v in pins.items()}
        self.bodies.append((name, (x, yc - 14, x + 40, yc + 14), dirs))
        return pins

    def ic(self, name, x0, y0, x1, y1, pins, stub=6, fs=6.5):
        """Rectangular IC body with pin stubs. pins = {pin: (side, pos)}, side in left/right/top/bottom, pos = y (left/right)
        or x (top/bottom). Pin names are drawn inside the body. Returns {pin: stub-end (x, y)}."""
        g = f'<rect x="{x0:g}" y="{y0:g}" width="{x1 - x0:g}" height="{y1 - y0:g}" style="{_style(fill="#fff")}"/>'
        T = lambda x, y, t, a: (f'<text x="{x:g}" y="{y:g}" style="font-family:Arial;font-weight:bold;font-size:{fs}px;'
                                f'text-anchor:{a}">{t}</text>')
        out, dirs = {}, {}
        for pn, (side, p) in pins.items():
            if side == "left":
                e, u, txt = (x0 - stub, p), (-1, 0), T(x0 + 3, p + fs * 0.35, pn, "start")
                g += f'<path d="M{x0 - stub:g},{p:g} H{x0:g}" style="{_style(WIRE)}"/>'
            elif side == "right":
                e, u, txt = (x1 + stub, p), (1, 0), T(x1 - 3, p + fs * 0.35, pn, "end")
                g += f'<path d="M{x1:g},{p:g} H{x1 + stub:g}" style="{_style(WIRE)}"/>'
            elif side == "top":
                e, u, txt = (p, y0 - stub), (0, -1), T(p, y0 + fs + 2, pn, "middle")
                g += f'<path d="M{p:g},{y0 - stub:g} V{y0:g}" style="{_style(WIRE)}"/>'
            else:
                e, u, txt = (p, y1 + stub), (0, 1), T(p, y1 - 3, pn, "middle")
                g += f'<path d="M{p:g},{y1:g} V{y1 + stub:g}" style="{_style(WIRE)}"/>'
            g += txt
            out[pn], dirs[pn] = e, (e, u)
        self.raw(name, g)
        self.bodies.append((name, (x0, y0, x1, y1), dirs))
        return out

    def raw(self, name, body):
        self.parts.append(f'<g inkscape:label="{name}" id="{name}">{body}</g>')

    def wire(self, *pts):
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            assert abs(x0 - x1) < 1e-6 or abs(y0 - y1) < 1e-6, f"diagonal segment {pts}"
            self.segs.append(((x0, y0), (x1, y1)))
        self.wires.append(f'<path d="M' + " L".join(f"{x:g},{y:g}" for x, y in pts) + f'" style="{_style(WIRE)}"/>')

    def dot(self, x, y):
        self.dots.append(f'<circle cx="{x:g}" cy="{y:g}" r="2" style="fill:#000;stroke:none"/>')
        return (x, y)

    def node(self, name, x, y):
        self.parts.append(f'<circle inkscape:label="{name}" id="{name}" cx="{x:g}" cy="{y:g}" r="2.25" '
                          f'style="fill:#fff;stroke:#000;stroke-width:{WIRE}"/>')
        return (x, y)

    def label(self, x, y, text, anchor="middle", plain=False):
        """'X_sub' -> italic X + upright subscript; else upright bold. (x, y) = baseline anchor.
        A leading '-' or '+' prefix outside the subscript is upright."""
        if "_" in text and not plain:
            a, b = text.split("_", 1)
            b, tail = (b.split("~", 1) + [""])[:2]       # 'V_d~/2': text after ~ leaves the subscript
            pre = ""
            if a[:1] in "−-":
                pre, a = "−", a[1:]
            t = (f'{pre}<tspan style="font-style:italic">{a}</tspan>'
                 f'<tspan style="font-size:70%;baseline-shift:sub">{b}</tspan>' + (f'<tspan>{tail}</tspan>' if tail else ""))
        else:
            t = text
        self.labels.append(f'<text x="{x:g}" y="{y:g}" style="font-family:Arial;font-weight:bold;font-size:{FS}px;'
                           f'text-anchor:{anchor}" xml:space="preserve">{t}</text>')

    def part_label(self, x, y, ref, value, side="start"):
        """Designator over value, two lines. (x, y) = where a single label would go.
        side "start"/"end": beside a vertical part, block centered on y; "above"/"below": centered on x, value/name nearest the body."""
        dy = {"start": (-P / 2, P / 2), "end": (-P / 2, P / 2), "above": (-P, 0), "below": (0, P)}[side]
        anchor = side if side in ("start", "end") else "middle"
        self.label(x, y + dy[0], ref, anchor)
        self.label(x, y + dy[1], value, anchor)

    def check_text(self, m=0.8):
        """Text boxes (measured in Arial Bold) that touch other text, a symbol body or a wire."""
        from PIL import ImageFont
        f = ImageFont.truetype("arialbd.ttf", 100)
        boxes, bad = [], []
        for t in self.labels:
            e = ET.fromstring(t.replace("xml:space", "space"))
            w = (e.text and f.getlength(e.text) or 0) + sum(
                f.getlength(c.text or "") * (0.7 if "70%" in c.get("style", "") else 1) for c in e)
            w *= FS / 100
            x, y = float(e.get("x")), float(e.get("y"))
            x0 = {"start": x, "middle": x - w / 2, "end": x - w}[e.get("style").rsplit("text-anchor:", 1)[1]]
            boxes.append(("".join(e.itertext()), (x0, y - 0.72 * FS, x0 + w, y + (0.2 * FS if len(e) else 0))))
        hit = lambda a, b: a[0] < b[2] + m and b[0] < a[2] + m and a[1] < b[3] + m and b[1] < a[3] + m
        for i, (t, b) in enumerate(boxes):
            bad += [f"text '{t}' touches text '{u}'" for u, c in boxes[i + 1:] if hit(b, c)]
            bad += [f"text '{t}' touches {n}" for n, c, _ in self.bodies if hit(b, c)]
            bad += [f"text '{t}' touches wire {p}->{q}" for p, q in self.segs
                    if hit(b, (min(p[0], q[0]), min(p[1], q[1]), max(p[0], q[0]), max(p[1], q[1])))]
        return bad

    def check(self, m=0.75):
        """Every wire meeting a symbol pin must leave it along the pin's outward direction, and
        no other wire may cross a symbol's bounding box (shrunk by m pt). Returns problems."""
        bad = []
        near = lambda a, b: abs(a[0] - b[0]) < 1e-3 and abs(a[1] - b[1]) < 1e-3
        for a, b in self.segs:
            for name, (x0, y0, x1, y1), dirs in self.bodies:
                approach = False
                for pn, (pxy, (ux, uy)) in dirs.items():
                    for e, o in ((a, b), (b, a)):
                        if near(e, pxy):
                            vx, vy = o[0] - e[0], o[1] - e[1]
                            if vx * ux + vy * uy < 0:   # doubling back through the lead/body
                                bad.append(f"{name}.{pn}: wire {a}->{b} arrives from the wrong side")
                            approach = True
                if approach:
                    continue
                sx0, sx1 = sorted((a[0], b[0])); sy0, sy1 = sorted((a[1], b[1]))
                if sx1 > x0 + m and sx0 < x1 - m and sy1 > y0 + m and sy0 < y1 - m:
                    bad.append(f"{name}: wire {a}->{b} crosses the symbol body")
        return bad

    # ---- output ----
    def save(self, box):
        """box = (x0, y0, w, h) page area in pt."""
        x0, y0, w, h = box
        bad = self.check()
        assert not bad, "layout check failed:\n  " + "\n  ".join(bad)
        for b in self.check_text():
            print("TEXT:", b)
        defs = "".join(ET.tostring(_LIB[s], encoding="unicode") for s in sorted(self.used))
        layer = lambda n, b: f'<g inkscape:groupmode="layer" inkscape:label="{n}" id="layer_{n}">{"".join(b)}</g>\n'
        svg = f'''<?xml version="1.0" encoding="UTF-8" standalone="no"?>
<svg xmlns="{SVGNS}" xmlns:xlink="http://www.w3.org/1999/xlink" xmlns:inkscape="http://www.inkscape.org/namespaces/inkscape"
     xmlns:sodipodi="http://sodipodi.sourceforge.net/DTD/sodipodi-0.dtd"
     width="{w/72:g}in" height="{h/72:g}in" viewBox="{x0:g} {y0:g} {w:g} {h:g}">
<sodipodi:namedview id="nv" inkscape:document-units="in" pagecolor="#ffffff" showgrid="true">
  <inkscape:grid id="grid" type="xygrid" units="in" spacingx="4.5" spacingy="4.5" empspacing="4" visible="true" enabled="true"/>
</sodipodi:namedview>
<defs>{defs}</defs>
{layer("Wires", self.wires)}{layer("Symbols", self.parts)}{layer("Junctions", self.dots)}{layer("Labels", self.labels)}</svg>
'''
        self.dir.mkdir(exist_ok=True)
        out = self.dir / f"{self.name}.svg"
        out.write_text(svg, encoding="utf-8")
        pdf, png = out.with_suffix('.pdf'), out.with_suffix('.png')
        if INK is None:    # no Inkscape: headless Edge prints the SVG to a page of the same size (PDF only)
            html = out.with_suffix('.print.html')
            html.write_text(f'<html><head><style>@page{{size:{w/72:g}in {h/72:g}in;margin:0}}body{{margin:0}}'
                            f'</style></head><body><img src="{out.name}" style="width:{w/72:g}in;height:{h/72:g}in;display:block"></body></html>',
                            encoding="utf-8")
            if pdf.exists():
                pdf.unlink()
            prof = pathlib.Path.home() / "AppData" / "Local" / "Temp" / "inkschem_edge"
            subprocess.run([EDGE, "--headless", "--disable-gpu", "--no-sandbox", "--no-pdf-header-footer",
                            f"--user-data-dir={prof}", f"--print-to-pdf={pdf}", str(html)], timeout=90)
            import time
            for _ in range(60):   # Edge returns before the PDF is written
                if pdf.exists() and pdf.stat().st_size > 0:
                    break
                time.sleep(0.5)
            time.sleep(1)
            html.unlink()
        elif INK != r"C:\Program Files\Inkscape\inkscape.com":   # Inkscape 1.x
            subprocess.run([INK, str(out), "--export-type=pdf", "--export-text-to-path",
                            f"--export-filename={pdf}"], check=True, capture_output=True)
            subprocess.run([INK, str(out), "--export-type=png", "--export-dpi=300", "--export-background=white",
                            f"--export-filename={png}"], check=True, capture_output=True)
        else:              # Inkscape 0.92
            subprocess.run([INK, "-z", str(out), "--export-text-to-path", f"--export-pdf={pdf}"],
                           check=True, capture_output=True)
            subprocess.run([INK, "-z", str(out), "--export-dpi=300", "--export-background=white",
                            f"--export-png={png}"], check=True, capture_output=True)
        print("wrote", out)
        return out
