---
name: pcb-connection-check-copper
description: "A KiCad 'unconnected' or track-end-off-pad flag is not an open: judge a connection by copper overlap in the plotted Gerber; re-check the latest save first"
metadata:
  type: feedback
---

Before you report an open, show that the copper does not touch.
- KiCad's `unconnected_items` and `track_dangling` look at where tracks end and where pads are anchored. A track that overlaps a pad
  without ending at its anchor can be flagged even though the copper connects.
- A complete connection is same-net copper that overlaps in the plotted F.Cu / B.Cu Gerber (`kicad-cli pcb export gerbers` on a
  scratch copy, then parse the pad flashes and the track draws). Report the overlap or the gap in um at each flagged pad.
- KiCad python `GetBoundingBox()` / `GetPosition()` and `GetEffectivePolygon()` for a pad can disagree by the pad offset. The Gerber
  is the reference.
- Check the board's mtime and `.history` before reporting. The user may have saved since the copy you checked.

**Why:** Claude reported 5 unconnected pads on a board from DRC alone, and all 5 did connect.

**How to apply:** in every PCB review or DRC summary. Related: [[pcb-layout]].
