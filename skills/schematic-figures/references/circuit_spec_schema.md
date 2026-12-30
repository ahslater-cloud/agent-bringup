# Circuit spec JSON schema

This is the input format `scripts/generate_vsdx.ps1` consumes via `-SpecPath`.

```json
{
  "outputPath": "C:\\<figures folder>\\<folder>\\<name>.vsdx",
  "components": [
    { "id": "R1", "master": "res", "x": 2.0, "y": 3.0, "angle": 0, "label": "R1\n10k" },
    { "id": "A1", "master": "Amp", "x": 4.0, "y": 3.0, "angle": 0, "flipX": false, "label": "A1" }
  ],
  "wires": [
    { "from": { "component": "R1", "pin": "2" }, "to": { "component": "A1", "pin": "in_plus" } }
  ]
}
```

- `outputPath` - where to write the final `.vsdx`. Default to a subfolder under
  the user's figures folder (written out as an absolute path) unless the
  user says otherwise.
- `font` (optional) - applied to every text run on the page, including text inside the
  masters. Defaults to `Arial` (the user's figures follow the Galal & Razavi JSSC 2003
  style: bold sans-serif).
- `wireWeightRatio` (optional, default 0.667 = 1 pt wires on 1.5 pt symbols) - wire stroke as a fraction of the symbol
  stroke. Wires are thin and symbol bodies heavy.
- Annotation text markup: everything is bold; `X_sub` or `M1` renders as an italic letter
  with an upright subscript (`V_DD`, `C_ESD`, `M1`), optionally led by an upright coefficient (`2V_DD`); a lone letter is italic (`C`, `2C`); values,
  units and words are upright. Give each part one label, its name or its value; stack name over value only for a part the text or tables refer to.
  Default size is `8 pt`.
- Wire options: `"via": [[x,y], ...]` gives explicit corner points (consecutive points must
  share x or y), and bypasses the router for wires it won't find on its own. `"return": true`
  exempts a global feedback return from the long-segment cap. Use both for feedback
  brought back along a bus row under the circuit, since inputs stay left and outputs right.
- Component `w`/`h` (optional) resize a box master (`Block`) non-uniformly; give such a component its own
  `pins: [{name,x,y,dir}]` in the resized local frame. Annotation tokens starting with `~` are drawn
  literally (upright, `~` stripped) - use it for net/pad names like `~V_LO_RF`. `scripts\schemlib.py`
  wraps all of this (fet/res/cap/block/port/rail helpers) and runs the generator.
- `groups` (optional) - `[{x0,y0,x1,y1,label,corner}]` heavy dashed boxes around
  functional blocks. The label is bold and goes in `corner` (`bottomleft` by default).
- The generator's default stencil is `assets\ClaudeStencil.vssx`. That
  copy is built from `assets\BaseStencil.vssx` by `scripts\build_claude_stencil.ps1`, which
  uses one symbol weight, thins the leads on pins listed in `pin_overrides.json`, and
  gives VDD a horizontal bar. Re-run that script after the base stencil or the
  pin overrides change.
- `components[].id` - your own short handle for referencing this part from `wires`, not
  written into the drawing.
- `components[].master` - the exact `NameU` of a master in ClaudeStencil.vssx (case
  matters less than exact text - e.g. `"res"`, `"cap"`, `"NMOS"`, `"Amp"`). See
  `component_catalog.json` for the full list of 58 names.
- `x`, `y` - placement in inches, page coordinates (Visio's origin is bottom-left, Y
  increases upward).
- `angle` - degrees, counterclockwise. Optional, default 0.
- `flipX` / `flipY` - optional booleans.
- `annotations` - optional top-level array of free-standing text boxes, drawn borderless
  and transparent so they sit cleanly next to a part:
  `{ "x": 1.9, "y": 3.15, "text": "R1  100", "width": 0.52, "height": 0.16, "size": "6 pt",
  "align": "center" }`. `x`/`y` are the box's CENTER in page inches; `width` defaults to
  0.5, `height` to 0.16, `size` to `"6 pt"`, `align` to `"center"`. **This is the right
  way to put a reference designator or value on a part** - see the `label` note below.
  Annotations take no part in wire routing, so place them clear of wires yourself and
  check the exported PDF.
- `label` - optional shape text. Prefer an `annotation` instead for anything longer than
  a character or two: Visio centers a shape's own text inside its bounding box, and these
  masters are tiny (a resistor is 0.25in wide), so `"R1
100"` as a label renders as a
  giant vertical `R 1 0 0` stack straight through the symbol - confirmed on a real
  export. Keep it **short** (a couple of characters, e.g. a
  reference designator like `"R1"` or `"R1\n10k"`) - these master symbols have small
  bounding boxes and Visio wraps long text character-by-character inside them, which
  looks broken. For a longer description, place a separate annotation instead of
  stuffing it into the component's own label.
- `wires[].from` / `.to` - `{ "component": "<id>", "pin": "<name-or-index>" }`.
  - For a master listed in `pin_overrides.json`, use the pin **name** from that file
    (e.g. `"gate"`, `"drain"`, `"source"` for NMOS/PMOS; `"base"`/`"collector"`/`"emitter"`
    for NPN/PNP; `"out"`/`"in_plus"`/`"in_minus"`/`"in_single"` for Amp/DiffAmp; `"1"`/`"2"`
    for res/cap/ind/etc).
  - For any other master (not yet hand-verified), pass the **0-based pin index** into
    that master's `pins` array in `component_catalog.json` instead - the generator falls
    back to that automatically, but treat the result as best-effort and check it
    visually (see `component_notes.md`).

## Workflow

1. Draft the circuit as an SVG/HTML artifact first for fast layout iteration with the
   user (component placement, what connects to what) - this is cheap to redo and lets
   the user redirect before committing to a real file.
2. Once the layout is approved, write the circuit spec JSON (to the scratchpad, not the
   deliverable folder) and run:
   ```
   powershell -File scripts\generate_vsdx.ps1 -SpecPath <spec.json> -Preview
   ```
   `-Preview` also exports a PNG next to the `.vsdx` so you can sanity-check the result
   yourself before handing it over (open the PNG with Read). The script itself re-opens
   the saved file via COM afterward and reports whether it loaded cleanly - always check
   that line for an error before telling the user the file is ready.
3. Tell the user where the `.vsdx` landed and that it's a real, fully editable Visio
   file - wires are genuinely glued to component pins (not just visually placed), so
   dragging a component in Visio afterward keeps the wire attached.
