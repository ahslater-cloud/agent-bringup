---
name: pcb-mechanical-drawing-style
description: "PCB mechanical drawings follow the user's Altium Draftsman example - zoned sheet, dual-unit [mil]/mm dims, drill table, notes"
metadata:
  type: feedback
---

PCB mechanical drawings must look like the user's reference sheet
(Altium Draftsman output), not a bare matplotlib plot.

- Landscape sheet with a double border and zone labels: A–E on the top and bottom edges, 1–4 on the sides.
- Each view has a title with its scale, e.g. "TOP (Scale 2:1)", "Drill Drawing View (Scale 1:1)", "Stacked Die Side View".
- Dimensions are drawn as thin blue lines with filled arrowheads. Labels are red, two lines: `[xxxmil]` above `yy.yymm`. Vertical labels are rotated.
- Drill table columns: Symbol / Count / Hole Size / Plated / Hole Tolerance, with gray striped rows and a Total row. Layer-stack legend when the stack is known.
- "Notes:" section with a numbered list. A second sheet holds detail and side views.

**Why:** the user supplied this example after Claude's first plain dimensioned plot.

**How to apply:** build new drawings to this spec. No generator is kept; write sheet/view/dimension/table/notes helpers from scratch. Related: [[pcb-kicad-toolchain]], [[report-style]].
