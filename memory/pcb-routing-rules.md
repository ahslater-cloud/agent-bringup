---
name: pcb-routing-rules
description: "The user's PCB routing standard for every board: MUST/SHOULD rules for widths, vias, angles, layers, pad entry / thermal equality, GND pours and vias, plane shapes, RF lines, keep-outs, silk, process"
metadata:
  type: feedback
---

The user's routing rules for every PCB project. They come from the user's corrections and their own hand-routing.
The user's words set the strength:
- **MUST** is a hard rule. A generator or checker fails on any violation.
- **SHOULD** is a strong target. It may be traded off, but the trade-off is stated in the hand-over.
- "should" is not "must".

**Net classification**
- MUST ask the user to classify the nets before routing: power / signal / RF, and which are dynamic (sharp edges or high frequency). Never infer a class from a net name or the schematic.
- Ask with a proposed table (net → class, dynamic yes/no) for the user to correct. Record the confirmed table in the project rules file, and ask again for any net added or renamed later.

**Units, widths, vias**
- MUST work in mils.
- MUST put everything Claude places or moves on the user's 0.05 mm grid: vias, track ends, zone corners, text and footprint
  positions. Snap every nudge or search result to 0.05 mm before writing it.
- SHOULD size tracks from the chosen fab's minimum DRC widths (see [[pcb-layout]] fab rules), not fixed numbers:
  - signals and breakout at the fab's minimum track width;
  - power on planes where the stackup has them (preferred); as traces, 10 mil after the breakout.
- MUST use only two via sizes, and set the net classes to match:
  - 10/20 mil (drill/pad) for signals and breakout;
  - 20/40 mil for power.
- SHOULD keep one width per run. The only steps are breakout → class width at the fan exit, and the pad neck. Never neck a run piecewise to squeeze it through; re-space or reroute instead.

**Geometry**
- MUST route every segment at 0, 45 or 90 deg.
- SHOULD take direct paths in line (source → its decoupling caps → connector), with no detours, stair-steps or zig-zags. Neighboring bends line up.
- SHOULD keep at least 10 mil (0.25 mm) spacing outside the breakout.
- SHOULD avoid long parallel runs at minimum spacing only when at least one of the two nets is dynamic: sharp edges or high
  frequency, such as RF / LO lines, clocks or fast amplifier outputs. DC power and bias rails may run in parallel at normal
  spacing. Each project lists its dynamic nets.
- SHOULD have no redundant copper of one net: no doubled or overlapping runs, no loops.

**Layers and vias**
- Both layers are routing layers. SHOULD keep the reference plane continuous under RF and impedance lines, under bare die / bond areas and under photodiodes or other sensitive nodes. Where a crossing is unavoidable, at most one per line, at right angles.
- SHOULD avoid running over or crossing another net's copper on the other layer only when at least one of the two nets is
  dynamic (sharp edges or high frequency). Static-to-static overlaps and crossings are fine. The rules above
  for RF lines, die and sensitive nodes still apply. A net never doubles over its own copper on the other layer (redundant copper).
- MUST make no unnecessary layer change. Every hop needs a blocked layer as its reason. Check each one by testing whether the run fits on the other layer at its class width and clearance. If it fits, remove both vias.
- SHOULD use a via pair at each power layer change.
- MUST leave no dangling vias and no via inside an SMD signal pad (fab vias are not filled). Vias are allowed in an IC's exposed thermal pad.
- For fine-pitch breakout, alternate the layers: neighboring pads go out on opposite layers, with the vias staggered just past the pads. Power drops to its plane (or the other layer) through a via pair at the fan exit; its caps are tapped through a via pair and a short stub.

**Pad entry and thermal equality** (why: unequal heat sinking tombstones or skews 2-terminal parts and makes hand soldering hard)
- MUST give both pads of every 2-terminal passive the same thermal connection:
  - 1-3 connections per pad;
  - each connection ends at the pad center and enters straight through a pad edge (0/45/90 deg);
  - nothing grazes a corner or slides over the pad;
  - no plane, trunk or other same-net copper touches one pad only.
- SHOULD enter pads at the track's class width. Pad-width stubs are fine when both pads match. Pour connections count as connections (spoke width = entry width).
- SHOULD end every track that touches any pad at that pad's center. Header and THT pins are entered from the IC side, and a 45 deg entry is fine.

**Ground and pours**
- MUST route no GND trace where the GND pour would fill. GND pads and vias join the pour through thermal relief.
- SHOULD never draw a zone over a trace. A power run is a track at its width, or a real plane with its own outline and no track under it.
- SHOULD place GND vias only where they do a job:
  - fences on both sides of RF lines, about 1.3 mm from the line center at about 1 mm pitch;
  - decoupling-cap returns, within 0.5 mm of the pad;
  - joining pour regions.

  No blanket grid or fill vias.
- SHOULD land every GND via in the main GND region on both layers (check after zone fill). A via into an island or sliver is useless, so leave no via-held slivers.

**Plane shapes** (inner power planes and split planes)
- SHOULD carry every power net on its plane from the connector to its decoupling-cap vias. Traces take over only from
  the cap via for the breakout to the IC. No power trunks, jumpers or detours between the connector and the caps. On a shared split layer this means the pieces' order around
  the board must match the order of the cap vias around the IC. Where two nets must cross, ask the user which one gives
  way before using any trace.
- MUST draw every plane outline edge at 0, 45 or 90 deg (user).
- SHOULD minimize the number of corners (user). The ideal is 4 per piece, a rectangle, or 6 for an L.
- MUST have no sharp points: every interior angle is 90, 135, 225 or 270 deg, never 45.
- MUST keep every neck between a piece's vias or pins at least the power trace width (10 mil); SHOULD make it 40 mil where
  it fits. Measure after the other-net via clearances are cut out.
- MUST make each net's plane one connected piece, and every piece must carry current. No piece floods a single pin only.
- SHOULD make the split gaps one width (e.g. 20 mil) and straight between corners, with shared boundaries between
  neighbours.
- SHOULD keep pieces compact (a rectangle or an L), with no fingers or corridors that snake.
- MUST hold the same pullback from the board edge and holes as the GND plane.
- SHOULD let no dynamic signal on the adjacent layer cross a split gap.
- Plane corners on the user's grid (above).
- SHOULD give the supply that decouples the die solid area under the die and its caps.
- Draw planes from rectangles: one box per supply around its vias and pins, bridges at 45 / 90 deg, straight gap channels.
  Score each candidate before it goes on the board. Never use Voronoi or pixel-grown shapes.

**RF**
- SHOULD run 50 ohm lines as close to the chip as the breakout allows, fenced on both sides.

**Keep-outs**
- SHOULD put no top copper under bodies that forbid it (transformers, optical modules, fiber exits), and nothing within 0.5 mm of a mounting-hole pad.

**Solder mask bridges**
- MUST flag a mask bridge (one aperture exposing two nets) at every 2-terminal SMD part: set `solder_mask_bridge` to error in the project.
- IC footprints are the breakout exception: set the footprint flag Allow bridged solder mask apertures (python `SetAllowSolderMaskBridges(True)`) on every U.
- KiCad 10 custom rules cannot change this check (`bridged_items` and others tested, no effect), so the footprint flag is the only per-part control. Intentional windows, such as an open-mask RF line, get DRC exclusions that the user sets in the GUI.

**Silkscreen**
- SHOULD give every silk text one orientation (horizontal, readable from the bottom edge) and set it all in caps. Never rotate a
  reference to make it fit: place it farther out at 0 deg and let the user move it.
- Silk that overlaps a solder mask opening (pad apertures, mask windows) is not printed. Treat every mask
  opening as a silk keep-out.
- SHOULD put no silk over pads or traces. A designator sits beside its own part, or stays on the fab layer.
- MUST put no silk over a via, text or graphics.

**Process**
- The user's edits come first: see [[pcb-layout]] (back up, diff, fold in).
- Never write a board or project that KiCad has open (`~*.lck`).
- A stuck router rips up whole traces and reroutes them after the stuck net.
- Check the fab's full rule set first: see [[pcb-layout]].
- MUST review the layer stackup with the user before applying it. Cover the layer count, each layer's role (signal / plane and its net), the copper weights, the
  dielectric thicknesses and material, and the impedance-line geometry that follows. Present it as a table with a
  recommendation, and wait for an OK.
- Ask the user when a rule conflicts with their placement.
- Put every rule KiCad DRC can express into the project's `.kicad_dru` (MUST as error, SHOULD as warning), so the user sees
  it in KiCad. Test each rule alone with a probe rule: KiCad drops the whole file without a message when one rule fails
  to parse. These are the rules DRC can hold:
  - via sizes by class;
  - no via in an SMD signal pad: `physical_clearance` with `B.Pad_Type == 'SMD'`, excluding IC exposed-pad numbers (set per project);
  - no GND tracks: `disallow track`;
  - silk over vias: `silk_clearance` with `A.Type == 'Via' || B.Type == 'Via'`. A `layer` clause breaks it.
  - dynamic-net spacing: `clearance`;
  - edge and hole pullbacks; thermal spokes.
  Angles, corners and plane shapes, thermal equality, hops, constant width, redundant copper, silk orientation and the
  plane-first power topology stay in the rule-score script.
- Score every board against this spec after each routing or edit step, with a rule-score check (MUST fails, SHOULD scored, with
  locations). No net is exempt, hand-routed or "fixed" copper included. DRC alone does not catch rule breaks.

**How to apply:** treat this as the routing spec of any new board. A project rules file holds only project-specific items (net lists, the allowed RF crossing, accepted exceptions) and points here. Related: [[pcb-layout]], [[pcb-kicad-toolchain]].
