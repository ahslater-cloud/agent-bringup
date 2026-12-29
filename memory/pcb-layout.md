---
name: pcb-layout
description: "PCB layout: placement / decoupling style, check every fab rule class from the fab's pages, diff user edits first; always save boards with zones filled; routing spec is in pcb-routing-rules"
metadata:
  type: feedback
---

**Layout style** (from the user's own edits to a module board):
- Decoupling caps at the minimum courtyard gap from supply pins; each cap's GND via on the IC side (smallest IC -> cap -> via loop).
- Feedback network tight to the op-amp FB/IN- pins, shortest loop first (100 Ω loops are trace-inductance dominated).
- Series/back-termination R right at the amplifier output; the 50 Ω line and its GND stitching start there.
- Rails take the direct path (no loops; 45° jogs fine). Power planes are preferred ([[pcb-routing-rules]]); on a 2-layer board keep power on the top layer when a top-side route exists. Use several vias at power layer changes.
- Input filter (ferrite + cap) compact and in line with the connector.
- Clearance: generate slightly above the fab minimum, and any home-grown DRC uses the exact fab minimum (e.g. 0.1524 mm for 6 mil, not 0.15).

**Fab rules: check every class, from the fab's own pages** (silk text was once 0.08-0.12 mm against OSH Park's 5 mil): when the fab service is chosen or changed, pull its spec table and KiCad rule page and check board setup + actual geometry for copper (track/space/connection), drills, vias, annular ring, hole-hole / hole-copper, edge, silkscreen stroke + text height, mask expansion / web, outline mill radius, and stackup (core, Dk). Script it on the saved board (KiCad python) and put the silk limits in a .kicad_dru so DRC enforces them.

**Leave the planes poured**: every board Claude writes is saved with all zones filled (ZONE_FILLER.Fill on every zone before Save, or kicad-cli pcb drc --refill-zones --save-board on the copy that gets written), never unfilled. Why: OSH Park fabs straight from the uploaded .kicad_pcb, so unpoured zones ship as no copper. Never generate deliverable Gerbers for an OSH Park board unless asked; scratch Gerber plots for checks ([[pcb-connection-check-copper]]) are fine.

**Routing rules** live in [[pcb-routing-rules]] (project-agnostic MUST/SHOULD spec).

**Review placement regularly:** re-check placement against these rules throughout layout (after initial placement, after each block is placed or routed, after any move), not only before handover, so a bad placement is caught before routing builds on it.

**User edits come first.** The user hand-edits generated `.kicad_pcb` files. If the board's mtime is newer than Claude's last generation (or KiCad's backups hold a newer zip): (1) copy it aside; (2) diff semantically (footprint at/rot, segments, vias, zones, text) vs the last generated board, both saved and zone-filled by KiCad's python; (3) fold every edit into the generator as parameters, dropping router artifacts only after learning why they exist (one cleared a via by 3 µm); (4) regenerate, diff again (cosmetic only), run full DRC.

**Why:** the user reviews as an RF/analog designer (short loops beat tidy routing) and expects Claude to learn from their layout edits.

**How to apply:** check these spots before handing over any generated PCB. Related: [[pcb-kicad-toolchain]], [[schematic-layout-quality]].
