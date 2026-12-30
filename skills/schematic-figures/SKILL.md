---
name: schematic-figures
description: Draw publication-quality circuit schematics, block diagrams and optical/photonic setup figures in the user's house style (Galal & Razavi JSSC style). Default route is Inkscape - a Python script using the bundled inkschem.py helper and symbol library writes an SVG and exports PDF/PNG. Also builds native editable Visio .vsdx files from the bundled stencil. Use whenever the user asks to draw, redraw or edit a schematic, circuit figure, block diagram, test-setup or optical diagram for a paper, report, slide or proposal, mentions Inkscape, an SVG figure, "my stencil", Visio or .vsdx, or wants a symbol added to the library. Not for data plots or for LTSpice .asc schematics.
---

# Schematic figures

## Pick the route

- **Inkscape (default).** Claude owns the iterations. A Python script writes the SVG; the script is the source of truth, so edit it and rerun, never hand-edit the exports.
- **Visio.** The user asks for a `.vsdx` or will drag parts by hand. Read `references/visio.md`.

Say which route and why in one line. The style and layout rules below apply to both.

| File | Use |
|---|---|
| `scripts/inkschem.py` | Inkscape helper: place by pin, wire, label, layout check, export |
| `assets/ClaudeSymbols.svg` | Symbol library the helper loads |
| `references/symbol-library.md` | Symbol ids, sizes, pins; how to add or rebuild symbols |
| `examples/mk_rc_buffer.py` | Smallest complete figure; copy it to start |
| `references/visio.md`, `scripts/schemlib.py` | Visio route |
| `assets/ClaudeStencil.vssx`, `assets/BaseStencil.vssx` | Visio stencil the generator uses; the source it is built from |

The master copies of `inkschem.py`, `schemlib.py` and `ClaudeSymbols.svg` are here. If the user has a figures folder with working copies (their figure scripts import from it), use those to draw, and after changing a helper copy it from here to there.

## Requirements

Inkscape 1.x (found through `$INKSCAPE`, the default install path, then `PATH`; without it only a PDF is made, through Edge), Python 3 and Arial. On Windows run scripts with `py -3`.

## Workflow (Inkscape)

1. Copy the example, or the closest existing figure script, to `<Name>/mk_<name>.py`. Name files by content, never by figure number.
2. Lay out in coordinates first: signal row, a column per stage, rails above, grounds below, feedback row at the bottom.
3. Place parts, wire to the pin coordinates that `place()` returns, add labels.
4. `save((x0, y0, w, h))` crops the page to the content. It runs the layout check and raises on any violation.
5. Open the PNG and look: labels touching bodies or wires, wires through labels, collinear signal path, polarity marks against the wiring.

Output goes to `<Name>/` beside the helper when the helper sits in a figures folder, otherwise under the current folder.

## inkschem API (pt, y down)

```python
s = Sch("Name")                            # -> Name/Name.{svg,pdf,png}
p = s.place("res", "R_F", x, y, pin="1", rot=90, flip=False)   # pin "1" lands on (x, y); returns {pin: (x, y)}
s.wire(p["2"], (x2, y), q["gate"])         # orthogonal segments only (asserts)
j = s.dot(x, y)                            # junction dot, T-junctions only
s.node("Vout", x, y)                       # hollow terminal circle, radius 2.25
s.label(x, y, "V_DD", anchor="middle")     # X_sub = italic + subscript; text after ~ leaves the subscript; plain=True is literal
s.fda(name, x, y)                          # fully differential amp
s.ic(name, x0, y0, x1, y1, {"IN": ("left", y)})   # IC box with named pin stubs
s.path(name, "M.. L..", w=WIRE)            # primitive geometry
s.raw(name, "<g>...</g>")                  # raw SVG
```

`WIRE` = 1 pt, `SYM` = 1.5 pt, labels 8.5 px bold Arial.

- `rot` is clockwise. Rotation and flip move the pins: always wire to the returned dict.
- `check()` sees library symbols, `fda` and `ic`. It does not see `path`/`raw` geometry or labels: check those on the PNG.
- Prefer adding a reusable symbol to the library over redrawing the same primitive in several figures.

## Style

- **Labels:** bold Arial; names are an italic letter with upright subscript, numbers and units upright. One label per part: the value when it is known, else the name. Exception: a part that an equation, table or the text refers to gets both, name stacked over value (`s.part_label`): beside a vertical part, centered above a horizontal one.
- **Label position:** beside the body, centered, about half a character away. Labels below a part need more offset (about 10-11 pt) than labels above (about 8 pt).
- **Strokes:** wires 1 pt, bodies 1.5 pt, terminal circles at wire weight. Parallel strokes in a symbol clear by at least one stroke width.
- **Dots** only at T-junctions. Port = small hollow circle. Bond pad = boxed X (`Pad`).
- **Supplies:** horizontal bar labeled `V_DD`, merged into one rail when shared. Each part gets its own ground directly below.
- **Functional blocks:** heavy dashed box, name in a corner.
- **Signal flow:** input at the left edge, output at the right edge on the same row, global feedback on a separate lower row.

## Layout

- Orthogonal wires only, fewest bends, about one symbol long. Place parts so connected pins are already collinear.
- No wire crosses a symbol or a label. No text touches text, a symbol or a wire.
- In-line two-ports keep input and output collinear.
- If moving a part removes a segment or bend, move the part. Supplies and grounds sit on their node, never off to the side.
- One wire per pin; branch at a junction dot.
- A net name sits on its net, closer to the wire than to any part.
- Prove any new automated check by breaking a throwaway copy.

Full rules and their reasons: `engineering-practices` skill, `references/schematic-layout-quality.md`, if installed.

## Optical and photonic figures

Waveguides are red 1.5 pt paths (`#ee1c1c`) drawn with `path`/`raw`, beside library parts (`MZI`, `Coupler`, `Laser`, `Phase_Shift`). When adapting an existing figure, match its style.

## Use in LaTeX

Include the PDF (its text is already converted to paths). Draw near final size so 8.5 px labels land near caption size.
