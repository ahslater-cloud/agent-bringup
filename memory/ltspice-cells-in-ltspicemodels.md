---
name: ltspice-cells-in-ltspicemodels
description: "Reusable LTSpice cells (subcircuit .lib + .asy symbol, e.g. an ESD source) go in the work folder's LTSpice\\LTSpiceModels, not outputs\\ or a project folder"
metadata:
  type: feedback
---

Reusable LTSpice cells (HBM ESD source, bond-wire model, protection clamp) go in `LTSpice\LTSpiceModels\` in the work folder, the user's shared model library.

- Layout: model and its unit test bench in `LTSpiceModels\<Cell>\<cell>.lib`; symbol at top level as `LTSpiceModels\<Cell>.asy` with `ModelFile` pointing at the `.lib`.
- Design-specific benches combining several cells are projects: their own folder under `LTSpice\`.

**Why:** an HBM source cell went to `outputs\`, then a project folder instead of the shared library.

**How to apply:** overrides the `outputs\` default for any reusable cell.
