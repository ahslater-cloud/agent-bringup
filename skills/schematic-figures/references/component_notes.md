# Component verification status

BaseStencil.vssx has 58 masters. `scripts/build_catalog.ps1` produces best-effort pin
data for all of them automatically (`component_catalog.json`), but the automatic
detection is **not fully reliable** - this file explains why, what's actually verified,
and how to verify more parts when a circuit needs one that isn't yet.

## Why automatic detection isn't trustworthy on its own

This stencil was hand-built over time and its masters aren't internally consistent:

- Some masters (`res`) define pins as a formal "Connection Points" ShapeSheet section
  directly on the dropped shape - reliable, unambiguous.
- Some masters (`NMOS`) are groups of individual lead-line shapes, and only some of
  those leads have a formal Connection Points row - real terminals can be missing a
  formal row (e.g. NMOS's gate has none), while formal rows sometimes mark *internal*
  glue joints rather than external pins.
- Some masters (`Amp`, `DiffAmp`) *do* have a complete, reliable formal Connection
  Points section, but it lives on a shape one level *below* the dropped instance (the
  instance is a Group wrapping a single shape that holds the real connections) -
  `build_catalog.ps1` doesn't currently look there, so it reports 0 pins for these even
  though good data exists.
- Some masters (`ind`) have no formal connection points and aren't a group of leads
  either - just a single curvy 2-D path - so there's nothing to detect at all; the pins
  are just the literal endpoints of that path.
- Some masters (`cap`) are a group of leads *and* decorative body strokes (the plate
  lines), and the decorative strokes' endpoints can coincidentally land exactly on the
  master's bounding-box edge too, fooling a purely-geometric "is this point on the edge
  and not shared with anything else" heuristic into treating them as pins.

Given that, `component_catalog.json`'s `geometric_edge_endpoints` data is a reasonable
starting point for exploration but should not be trusted blind for anything that
matters - verify visually (see below) before wiring a circuit to it, especially for
grouped/multi-pin masters.

## What's hand-verified today

`pin_overrides.json` has confirmed, correct pin data (cross-checked against the raw
master XML and, where relevant, the visible `+`/`-` text labels on `DiffAmp`) for:

`res`, `cap`, `ind`, `GND`, `VDD`, `NMOS`, `PMOS`, `NPN`, `PNP`, `Amp`, `DiffAmp`,
`Diode`, `Diode2`, `Node`

Two caveats worth knowing about even for these:
- **PMOS drain/source** and **VDD's** are positionally solid but the drain-vs-source
  *naming* on PMOS is a best guess (same top/bottom convention as NMOS) - flip it if a
  bias-sensitive circuit comes out backwards.
- **`Diode` / `Diode2`** were verified by rendering the dropped masters with markers on
  the two candidate lead endpoints: both are vertical with the cathode bar and triangle
  apex at the TOP, so the anode is the bottom lead. `Diode2` is identical geometry with a
  solid-filled triangle. This stencil has **no Zener or bidirectional-TVS symbol** - if a
  circuit needs one, draw it from plain diodes and say so in an annotation.
- **`Amp`/`DiffAmp`'s `in_plus`/`in_minus`** naming is confirmed by `DiffAmp`'s visible
  `+`/`-` text decorations, which sit at the same relative positions as `Amp`'s row 2/3
  - high confidence, but there's no third independent source to cross-check against.

Everything else (logic gates, ADC/mixer/comparator-style blocks, switches, diodes, RF/
optics symbols, sources like VDC/sine/noise, etc.) is unverified best-effort data only.

## Verifying a new part before relying on it

When a circuit needs a master that isn't in `pin_overrides.json`:

1. Look it up in `component_catalog.json` first - if it already has a plausible pin
   count (2 for a simple part, 3-4 for a transistor/gate-ish part), it might just work;
   try it and inspect the result.
2. If the count looks wrong (0, or obviously too many - see the `cap` story above),
   render a labeled diagnostic image to see the master's actual pin geometry before
   guessing: drop the master via COM onto a small scratch page, draw a small circle at
   every leaf line's Begin/End point (recurse into `shape.Shapes` at any depth - watch
   out for masters nested two levels deep like `Amp`, not just one) plus every formal
   `Connections.X#`/`Y#` row, label each with an index, export the page as PNG at a
   *small* page size (a few inches, not the default - the master symbols are tiny and
   the exported image needs to be zoomed in to be legible), and read the image. This is
   exactly the process used to build the verified list above; there's no saved script
   for it yet in this skill folder because each pass needed hand-tuning, but the
   PowerShell pattern is straightforward COM: `Documents.OpenEx` the stencil read-only,
   `Documents.Add("")` a scratch doc, `Page.Drop`, `Page.DrawOval` + `.Text` for labels,
   `Page.Export(path)`.
3. Once you know the true pins, add an entry to `pin_overrides.json` following the
   existing examples (`kind`: `top_level_row` for a formal row on the dropped instance
   itself, `nested_top_level_row` for a formal row one `Shapes.Item(path)` level down,
   `leaf_endpoint` for an unlabeled lead-line endpoint identified by its position in the
   group, or `literal_local_xy` for a non-grouped shape with no formal rows at all like
   `ind`).
4. Re-run the actual circuit and check the exported preview / reopen-verification.
