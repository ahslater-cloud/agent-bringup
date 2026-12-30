---
name: figure-style
description: "Schematic figures: Galal & Razavi JSSC 2003 style (bold Arial, italic letter + subscript, value only, or name over value when the text refers to the part, 1 pt wires on 1.5 pt symbols); input LEFT, output RIGHT, feedback on a lower row"
metadata:
  type: feedback
---

**Signal flow:** input terminal at the LEFT edge, forward path left to right, the circuit's output always at the RIGHT edge on the same row. Global feedback returns right-to-left along a separate lower row, even if the wire is long.

**Style** (Galal & Razavi, "Broadband ESD Protection Circuits in CMOS Technology", JSSC 2003):
- Bold Arial labels. Names are an italic bold letter with upright subscript (C_1, R_S, V_DD); numbers and units upright bold ("50 Ω").
- **Name and value together** only for a part that an equation, table or the text refers to by symbol; every other part keeps one label.
  - Two lines, name over value, never on one line ("C1 500f") and no "=".
  - Vertical part: beside the body, block centered on it, both lines aligned to the body side. Horizontal part: both lines centered above the body; below it on a bottom row.
  - Line pitch ~1.1x the font size. Stacked parts (dividers) spread apart so each pair reads as its own block.
  - The symbol matches the table and equations exactly (R_SET, not R11); repeated parts with one value share one symbol.
  - inkschem: `s.part_label(x, y, "R_1", "665 Ω", side)`; `save()` prints a `TEXT:` line for each text overlap; clear them all except text placed inside a block on purpose.
- Otherwise one label per part: name OR value. **Use the value whenever it is known** ("50 Ω", "10 nF"); a name only for parts with no value yet or a generic symbol. Strip values only when the user asks for a generalized version. Letter height ~half a resistor body, beside the body, centered, ~half a character away.
- Wires 1 pt; symbol bodies 1.5-1.75 pt, lighter where a dense circuit clots (stencil `WireRatio` / `wireWeightRatio` = 0.667). Terminal markers (hollow circle + lead) at wire weight.
- Parallel strokes inside a symbol clear by >= one stroke width (FET gate plates merged at 1.75 pt; the stencil build enforces it).
- Filled dots only at T-junctions; port/probe = small hollow circle; bond pad = boxed X.
- Supply = bold horizontal bar labeled V_DD, merged into one rail when shared; each part gets its own ground directly below.
- Functional blocks in a heavy dashed box, name in a corner. Figure file names never carry figure numbers.

**Why:** the user adopted this style in place of Times New Roman and equal wire/symbol weight, raised wires 0.7 -> 1 pt, and wants outputs always on the right. Lesson from the input-side mix-up: when a two-option question gets only "yes", re-ask in yes/no form.

**How to apply:** every schematic figure, any tool ([[figure-workflow]]).
