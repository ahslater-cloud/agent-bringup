"""Combine per-master Visio page exports (export_svg_symbols.ps1) into one Inkscape symbol
library, Figures/ClaudeSymbols.svg. One <symbol> per master, viewBox = the master's own
bounding box in pt (y down), so a symbol inserted at (x, y) has its lower-left corner at
(x, y + h*72). Pins from pin_overrides.json are stored as data-pins (pt, symbol frame) and
drawn as invisible <circle class="pin"> markers that Inkscape snaps to.
usage: py -3 build_svg_symbols.py <export_dir> <out.svg>"""
import json, re, sys, pathlib, xml.etree.ElementTree as ET

SVG, V = "http://www.w3.org/2000/svg", "http://schemas.microsoft.com/visio/2003/SVGExtensions/"
ET.register_namespace("", SVG)
M = 36.0  # export margin, pt (0.5 in)
src, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
pins = json.loads((pathlib.Path(__file__).parent.parent / "references/pin_overrides.json")
                  .read_text(encoding="utf-8"))["masters"]
meta = json.loads((src / "masters.json").read_text(encoding="utf-8-sig"))

def css(root):
    s = root.find(f".//{{{SVG}}}style")
    return {k: v.strip() for k, v in re.findall(r"\.(st\d+)\s*\{([^}]*)\}", s.text if s is not None else "")}

def clean(el, cls):
    for c in list(el):
        if not c.tag.startswith(f"{{{SVG}}}") or c.tag in (f"{{{SVG}}}title", f"{{{SVG}}}desc", f"{{{SVG}}}style"):
            if c.tail:  # Visio puts the text content after <v:tabList/>; keep it
                el.text = (el.text or "") + c.tail
            el.remove(c); continue
        clean(c, cls)
    for k in [k for k in el.attrib if k.startswith(f"{{{V}}}") or (k == "id" and "--" not in el.get(k))]:
        del el.attrib[k]
    if "class" in el.attrib:
        st = cls.get(el.attrib.pop("class"), "")
        el.set("style", st + (";" + el.get("style") if el.get("style") else ""))
    if el.tag == f"{{{SVG}}}rect" and "stroke:none" in el.get("style", "") and "fill:none" in el.get("style", ""):
        el.set("visibility", "hidden")  # Visio text boxes: keep out of render and bbox snapping

lib = ET.Element(f"{{{SVG}}}svg", {"width": "8.5in", "height": "11in", "viewBox": "0 0 612 792"})
ET.SubElement(lib, f"{{{SVG}}}title").text = "Claude schematic symbols"
defs = ET.SubElement(lib, f"{{{SVG}}}defs")
used = set()
for m in meta:
    txt = (src / m["file"]).read_text(encoding="utf-8")
    if txt.count("<g ") > txt.count("</g>"):  # Visio truncates some exports (Dflop): close the groups
        print("  repaired truncated export:", m["name"])
        txt = txt.replace("</svg>", "</g>" * (txt.count("<g ") - txt.count("</g>")) + "</svg>")
    root = ET.fromstring(txt)
    cls = css(root)
    vb = [float(v) for v in root.get("viewBox").split()]
    w, h = m["w"] * 72, m["h"] * 72
    # Visio page SVG: y down, page height vb[3]; shape occupies x M..M+w, y vb[3]-M-h..vb[3]-M
    sid = re.sub(r"[^A-Za-z0-9_-]", "_", m["name"]).strip("_") or "sym"
    while sid in used: sid += "_"
    used.add(sid)
    p = [{"name": q["name"], "x": round(q["x"] * 72, 3), "y": round(h - q["y"] * 72, 3), "dir": q.get("dir")}
         for q in pins.get(m["name"], {}).get("pins", [])]
    root_style = cls.get(root.get("class", ""), "")  # fill:none, font-size:12px - inherited by every part
    sym = ET.SubElement(defs, f"{{{SVG}}}symbol", {
        "id": sid, "viewBox": f"{M:g} {vb[3]-M-h:g} {w:g} {h:g}", "style": root_style + ";overflow:visible",
        "data-visio-master": m["name"], "data-pins": json.dumps(p)})
    ET.SubElement(sym, f"{{{SVG}}}title").text = m["name"]
    for c in root:
        if c.tag == f"{{{SVG}}}defs":  # arrow markers (NMOS/PMOS source arrows): keep, ids made unique
            for e in c.iter():
                if e.get("id"): e.set("id", f"{sid}--{e.get('id')}")
        if c.tag in (f"{{{SVG}}}g", f"{{{SVG}}}defs"):
            clean(c, cls); sym.append(c)
    XL = "{http://www.w3.org/1999/xlink}href"
    for e in sym.iter():
        if "url(#" in e.get("style", ""): e.set("style", e.get("style").replace("url(#", f"url(#{sid}--"))
        if e.get(XL, "").startswith("#"): e.set(XL, f"#{sid}--" + e.get(XL)[1:])
    for q in p:
        ET.SubElement(sym, f"{{{SVG}}}circle", {"class": "pin", "data-pin": q["name"], "r": "0.5",
            "cx": f"{M + q['x']:g}", "cy": f"{vb[3] - M - h + q['y']:g}", "style": "fill:none;stroke:none"})
ET.ElementTree(lib).write(out, encoding="utf-8", xml_declaration=True)
print(f"{len(used)} symbols -> {out}")
