---
name: schematic-layout-quality
description: "Every schematic in any tool: orthogonal wires around symbol+label keep-outs, compact, collinear paths; NO text overlapping text, symbols or wires (scripted check); render and look"
metadata:
  type: feedback
---

Electrically correct is not done. In any tool:
- Wires are horizontal/vertical segments only, routed around a keep-out per symbol that includes its designator/value text.
- Compact: wire runs about a symbol's length; place parts so connected pins are collinear; no wire a part move could delete; supplies/grounds sit on their node.
- In-line two-ports keep input and output collinear; net names sit on their net; labels below a part get more offset than labels above.
- Wires thinner than symbols (1 pt on 1.5 pt, ratio 0.667; [[figure-style]]); check all three "connected" failure modes; prove each check fires by breaking a copy.
- No net over a symbol: a wire may touch a symbol only where it ends on that symbol's pin tip (no wire through a body, pin, power or PWR_FLAG symbol). A flag sits at the end of its own stub.
- No text overlaps anything (0.3 mm clearance; touching labels read as one): every visible text (notes, net labels, designators, values, other shown fields) must clear other text, every symbol body and pin, and every wire (a label's own wire at its anchor excepted). Check it with a script, not by eye; fix every hit before handover.
- Run the geometry checker, then render and look before handing over.

**Why:** accumulated user corrections across LTSpice and Visio sessions (diagonal wire through a body, labels touching parts, misaligned buffer output).

**How to apply:** read `engineering-practices` skill `references/schematic-layout-quality.md` (full rules, LTSpice numbers) before placing a symbol; translate the rules into each new tool's units.
