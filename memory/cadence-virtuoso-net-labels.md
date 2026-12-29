---
name: cadence-virtuoso-net-labels
description: "Virtuoso layout shows no net names: either sub-cells lack terminals (check with q / CIW) or the top view has no connectivity (Layout L vs XL)"
metadata:
  type: reference
---

No net names on layout pins after enabling display options (`e` -> Nets, Pin Names, Instance Pins; `pin`/`label`/`text` purposes visible in LSW; display stop level 20+) has two causes:

1. **Sub-cells have no terminals.** A rectangle on `M1 pin` is not a pin unless bound to a terminal. Select it and press `q` (a real pin shows type *Pin* with a Terminal Name), or in the CIW: `geGetEditCellView()~>terminals~>name` (`nil` = none). Fix: Create -> Pin with terminal name, I/O type and *Display Terminal Name As Label*, overlapping real metal.
2. **Top view has no connectivity.** Plain Layout L has no nets. Needs Layout XL/EAD, `Connectivity -> Design Setup` pointed at the schematic, then `Connectivity -> Update -> Components and Nets`.

Discriminator: instance pins visible but unlabeled -> (2); instance pins not visible -> (1). PDK pcells already carry terminals, which points at (2). Use Create -> Wiring -> Wire (net-aware) rather than plain paths.

**Why:** worked out in a Q&A session; that case was never confirmed (Layout L vs XL).

**How to apply:** any Virtuoso layout question about missing net/pin names.
