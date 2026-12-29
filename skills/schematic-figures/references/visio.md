# Visio route (.vsdx)

Use when the user asks for a `.vsdx` or will drag parts by hand. Paths below are relative to the skill root. `scripts/schemlib.py` builds the circuit spec from placed parts (fet/res/cap/block/port/rail helpers) and runs the generator.

## What this produces, and in two stages

The user wants **both** a fast way to iterate on layout and a real final deliverable:

1. **Draft first, as an SVG/HTML artifact.** Sketch the circuit's component placement
   and connectivity as a quick inline visual (see the `artifact-design` /
   `artifact-diagramming` skills for how to draw a clean schematic-style diagram in an
   artifact). This is cheap to redo, so get the topology and rough layout approved by
   the user before touching Visio.
2. **Once approved, generate the real `.vsdx`** with `scripts/generate_vsdx.ps1`, driven
   by a circuit spec JSON (see `references/circuit_spec_schema.md`). This drops actual
   masters from the user's stencil, positions and labels them, and **glues** wires to
   real named connection points - not just visually-adjacent lines. Because it's a
   genuine glue relationship, dragging a component around in Visio afterward keeps its
   wires attached, exactly like the user built it by hand.

Don't skip straight to step 2 for anything beyond a trivial 1-2 component request - the
whole point of the artifact draft is to catch a wrong topology before spending a Visio
automation round-trip on it.

## Why this drives Visio via COM instead of writing the .vsdx file directly

`.vsdx` is a zip/OOXML format, and hand-authoring it byte-for-byte turned out to be far
more error-prone than letting Visio do it: grouped master symbols (transistors, op-amp
blocks) have internal sub-shape structure and glue relationships that are non-trivial to
replicate correctly by hand, but trivial for Visio itself to get right. Visio 2016 is
installed on this machine and is COM-automatable (`New-Object -ComObject
Visio.Application`), so `generate_vsdx.ps1` opens the user's stencil, drops masters onto
a real page, sets their position/rotation/text, glues wire shapes to named pins, and
saves - then reopens the saved file fresh to confirm Visio itself can load it without a
repair prompt before calling the job done.

## Process hygiene - use the session helper, never kill by name

**Never clean up a lingering Visio process by killing everything named `Visio` /
`VISIO.EXE`.** The user runs Visio interactively for their own work and may have a
separate session open with unsaved work that a name-matched kill can't distinguish from
one this skill launched (during development the user genuinely had a drawing
open while these scripts were running).

Two measured quirks of this Visio build make naive cleanup leak a process per run, so
**always go through `scripts/visio_session.ps1`** (`New-VisioSession` /
`Close-VisioSession`) rather than hand-rolling COM setup and teardown:

- `Application.Quit()` **does not terminate the process here** - verified with no
  documents open, after marking documents `Saved` and releasing every RCW plus forcing a
  GC. Relying on it alone leaks an invisible `VISIO.EXE` every single invocation, which
  is exactly what happened (15 orphans accumulated before the user noticed).
- `Application.ProcessID` is **not an OS process id** on this build - it returns an
  internal instance counter (e.g. 48591) that matches no real process, so cleanup keyed
  on it silently targets nothing.

`New-VisioSession` therefore snapshots the `VISIO` PIDs before creating the Application
and diffs afterwards to establish exactly which process is ours. `Close-VisioSession`
closes documents (marking them `Saved` first so no invisible save prompt can block),
releases COM references, asks for a graceful `Quit()`, then **verifies** - force-stopping
only those specific owned PIDs if they outlive a short grace period, and reporting what
it stopped versus left alone. The user's pre-existing sessions are in the "before"
snapshot and are structurally excluded from anything the cleanup can touch.

Also open the stencil read-only - `Documents.OpenEx(path, visOpenRO -bor visOpenDocked)`
- so nothing here can modify or lock the user's actual stencil file.

One gotcha if you extend the helper: don't add `Set-StrictMode` to it. It's dot-sourced,
so strict mode would apply to the calling script too and break the ordinary "read an
optional property off a `ConvertFrom-Json` spec object" pattern (use the generator's
`Get-SpecProp` helper for those reads).

## Building a circuit

1. Figure out which masters the circuit needs and check `references/pin_overrides.json`
   for hand-verified pin names, and `references/component_catalog.json` for the full
   58-part list and best-effort pin data on everything else. `references/
   component_notes.md` explains what's verified vs. not, and how to verify a new part
   if the circuit needs one that isn't yet - do that verification pass rather than
   guessing blindly at pin wiring for an unverified multi-pin part.
2. Write a circuit spec JSON (component placements + labels + wires by pin name/index) -
   see `references/circuit_spec_schema.md` for the exact format and worked examples.
   Save it to the scratchpad, not the deliverable folder.
3. Run it:
   ```
   powershell -File scripts/generate_vsdx.ps1 -SpecPath <spec.json>
   ```
   Default the output path (inside the spec) to a subfolder under
   the user's figures folder (written out as an absolute path) unless the
   user says otherwise. It exports a PDF and an SVG next to the `.vsdx` (pass `-SkipPdf` /
   `-SkipSvg` to suppress); deliver the SVG alongside the `.vsdx` and PDF (don't review the
   SVG through PyMuPDF - it ignores Visio's inherited `fill:none` and paints solid blocks;
   browsers render it correctly);
   rasterise that with PyMuPDF at ~400 dpi and **actually look at it** - crop and zoom into
   each part with PIL, because a schematic a few inches across renders small and gaps at
   pin level are invisible at full-page scale. Every defect found so far - a resistor lead
   not reaching its wire, junction dots swallowed by thicker wires, labels wrapping through
   a symbol - was found this way and not by reading the spec.
4. Read the script's own report before handing anything over. It prints, and fails on:
   - `reopened:` - Visio itself re-opened the saved file without a repair prompt.
   - `checks:` - no diagonal segments; no segment longer than twice the largest symbol;
     every wire stroked at the intended wire weight (symbol weight x `wireWeightRatio`, default 0.667); every wire's segments meeting each
     other; every terminal end landing on its pin, glued to it, and sitting on that
     symbol's actually-drawn geometry; every junction carrying enough wire ends to be a
     junction.
   - `strokes:` - the symbol weight wires were matched to, and the glued-ends tally.
   - `note:` (when present) - the stencil's masters are not internally consistent about
     stroke weight, so this says what the spread was and which value won.
   Treat anything other than `PASS` as a defect to fix, not a warning to pass along. A
   `GAP AT SYMBOL` in particular means that master's entry in `pin_overrides.json` is
   wrong - the stencil's formal connection points are not always where the lead is drawn
   (`res` had one 0.083in past the end of its body) - so re-verify the pin rather than
   nudging the placement until the gap closes.
5. Put reference designators and values in `annotations`, not in a component's `label`.
   Visio centers a shape's own text inside its bounding box and these masters are tiny, so
   a label of more than a character or two renders as a vertical character-per-line stack
   through the symbol. Annotations are free-standing borderless text boxes you position
   yourself - see `circuit_spec_schema.md`.
6. Hand the user the `.vsdx` (use `SendUserFile`) and tell them plainly it's a real,
   fully editable Visio file built from their own stencil - they can open it, drag
   things around, and the wiring stays glued.

## Regenerating the component catalog

The stencils are in `assets/`: `BaseStencil.vssx` (the user's own symbols, only ever read) and
`ClaudeStencil.vssx` (built from it by `scripts/build_claude_stencil.ps1`; the generator uses this one).
If the user edits BaseStencil.vssx (adds/changes masters), rebuild ClaudeStencil.vssx and re-run
`scripts/build_catalog.ps1` to refresh `references/component_catalog.json`. This is
automatic/best-effort data only - it does not update `pin_overrides.json`, which is
hand-curated (see `component_notes.md` for why, and how to add to it).
