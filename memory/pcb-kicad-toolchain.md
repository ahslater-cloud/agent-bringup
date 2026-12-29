---
name: pcb-kicad-toolchain
description: "PCBs: KiCad version varies by machine (ls Program Files\\KiCad; 9.x needs python zone fill); Altium AD23 imports only KiCad 6, user now on AD26.11; ask which tool a board targets"
metadata:
  type: reference
---

- **KiCad is installed, version varies by machine** (9.0.6, 10.0.7, 10.0.8 seen). Always `ls "C:\Program Files\KiCad"` first. Run checks on a copy of the project in a scratch folder.
  - 10.x: `kicad-cli pcb drc --refill-zones --schematic-parity --severity-all`.
  - 9.x: no `--refill-zones`; fill with KiCad's python (`<KiCad>\9.0\bin\python.exe`: `pcbnew.LoadBoard` -> `pcbnew.ZONE_FILLER(b).Fill(b.Zones())` -> `pcbnew.SaveBoard`), then `kicad-cli pcb drc --schematic-parity --severity-all`.
- **KiCad python text boxes:** `PCB_TEXT.GetBoundingBox()` is about 2x the glyphs; place silk with `GetEffectiveTextShape().BBox()` (matches DRC).
- **starved_thermal severity** lives only in the .kicad_pro `rule_severities`: a .kicad_dru `(severity warning)` rule does not change it. The spoke rule syntax is `(constraint min_resolved_spokes 2)`; `(min 2)` silently drops the whole .kicad_dru.
- **Never `pcbnew` Save into the project folder a board that was loaded from somewhere else** (scratch, backups). With no
  .kicad_pro beside the source, KiCad loads default rules and writes them into the target's `.kicad_pro`. That wipes the
  net classes and fab rules: it happened once and DRC showed 113 clearance errors. Load from the project path,
  or copy the .kicad_pro next to the scratch board first. Back up the .kicad_pro with the board.
- **OSH Park takes the `.kicad_pcb` directly**. Don't generate Gerbers for an OSH Park order; the fab drawing's data note names the board file.
- **Altium:** the user now works in AD 26.11.1; AD23 is also installed. AD23's KiCad importer (an extension) reads only KiCad 6; AD 24.6+ reads 7/8+. KiCad 9 can't save older formats, so for an AD23 target emit KiCad 6 via the down-converting generators. Check which Altium a project uses before choosing a format.
- **Not every board goes to Altium**; ask before adding Altium import notes.
- Always draw **wired** schematics (the user rejected a label-on-every-pin sheet). Ship a BOM CSV with exact MPNs for Altium Manufacturer Part Search.
- Generators: `engineering-practices` skill `references/kicad-pcb-generators.md`.

**Why:** KiCad availability changed between sessions and machines, and boards move between KiCad and Altium.

**How to apply:** any KiCad/Altium board work. Related: [[pcb-layout]], [[pcb-mechanical-drawing-style]].
