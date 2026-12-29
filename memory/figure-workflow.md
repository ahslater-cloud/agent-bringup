---
name: figure-workflow
description: "Figures: Claude picks Visio or Inkscape (inkschem.py + ClaudeSymbols.svg); output in Figures\\<Name>\\ not outputs\\; add reusable blocks to ClaudeStencil.vssx without asking"
metadata:
  type: feedback
---

- **Tool choice is Claude's.** Default to Inkscape (Python-written SVG; reliable, fast, exact style) when Claude owns the iterations; Visio when the user will drag parts by hand or asks for a `.vsdx`. Say which tool and why in one line. Same rules either way: [[figure-style]], [[schematic-layout-quality]].
- **Location:** each figure in its own `Figures\<Name>\` folder in the work folder, with its PDF/PNG/SVG renders and spec/script, not `outputs\`, unless the user names another destination.
- **Notes:** per-figure context (instrument assignments, layout decisions, blockers, draft caption) goes in `Figures\<Name>\README.md`, written first, not in context packages or memory.
- **Stencil:** when a figure needs a block Claude expects to reuse (e.g. DiffAmpM, an op-amp with inverting input on top), add a master to `ClaudeStencil.vssx` (in the skill's `assets\`) via `build_claude_stencil.ps1` with a verified `pin_overrides.json` entry, rebuild, mention it in one line. Never hand-place one-off geometry instead; never let a script edit the user's own `BaseStencil.vssx`, which the build only reads. Regenerate `ClaudeSymbols.svg` after any stencil rebuild.
- Recipe, helpers and symbol library: `schematic-figures` skill. It holds the masters of `inkschem.py`, `schemlib.py`, `ClaudeSymbols.svg` and both stencils; `Figures\` has working copies that the figure scripts import. Edit the master, then copy it to `Figures\` and `~/.claude/skills`.

**Why:** the user left the tool choice to Claude, keeps drawings in `Figures\`, and gave standing permission to add reusable blocks to the stencil.

**How to apply:** every figure or schematic drawing request.
