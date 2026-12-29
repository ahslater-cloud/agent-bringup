# LTSpice .asc Schematic Format

`.asc` is a plain-text description of a schematic — wires, symbols, and labels positioned on a grid — that LTSpice's editor draws and lets the user edit visually. Treat everything here as **best-effort**: it's for giving the user something that looks like a normal LTSpice schematic when they open it, not a guarantee of a clean drawing. The `.cir` netlist is still the authority on what the circuit actually is.

## File skeleton

```
Version 4
SHEET 1 880 680
WIRE 96 80 96 48
WIRE 96 80 32 80
...
FLAG 96 208 0
SYMBOL res 80 64 R0
SYMATTR InstName R1
SYMATTR Value 1k
...
TEXT 40 280 Left 2 !.tran 5m
TEXT 40 320 Left 2 ;fc = 1/(2*pi*R*C) = 1.6kHz
```

- `Version 4` and `SHEET 1 <width> <height>` are always the first two lines. Pick a sheet size generous enough for the circuit (e.g. `SHEET 1 1000 700` for a handful of parts); LTSpice will happily let the user resize it, so don't overthink this.
- Coordinates are in a schematic grid where the base unit is 16. Keep every coordinate you emit a multiple of 16 (ideally multiples of 32 or 64 for spacing between parts) — off-grid coordinates make wires fail to connect visually even if electrically the netlist is right.

## Wires

```
WIRE x1 y1 x2 y2
```

One `WIRE` line per straight horizontal or vertical segment (LTSpice wires are orthogonal — no diagonals). A multi-segment connection is just several `WIRE` lines whose endpoints share a coordinate.

## Symbols

```
SYMBOL <library_part> <x> <y> <rotation>
SYMATTR InstName <name>
SYMATTR Value <value>
```

- `<library_part>` is the part name as it appears in LTSpice's component library, lowercase for the basic passives: `res`, `cap`, `ind`, `diode`, `npn`, `pnp`, `nmos`, `pmos`, `voltage`, `current`. Subfolder parts use a backslash, e.g. `SYMBOL SpecialFunctions\\sample ...` or `SYMBOL SPECIALFUNCTIONS\\VARISTOR ...` — match the case and path style used by the actual example if you're unsure, since the library is organized in folders.
- `<x> <y>` is the position of the symbol's anchor (top-left of its bounding box in schematic coordinates), snapped to the grid.
- `<rotation>` is one of `R0 R90 R180 R270` (rotated) or `M0 M90 M180 M270` (mirrored then rotated). `R0` is the default orientation as drawn in the library — use it unless you specifically need a part flipped to avoid a wire crossing back on itself.
- `SYMATTR InstName <name>` sets the reference designator (R1, C2, Q3, ...) — must be unique per component and should match the name used in your `.cir` netlist so the two artifacts stay consistent.
- `SYMATTR Value <value>` sets the component value or source function, in the same syntax as the netlist (`1k`, `100n`, `SIN(0 1 1k)`, etc.).
- A few parts need extra attributes beyond `Value` (e.g. a op-amp or transistor model): add `SYMATTR Value <model_name>` the same way, or for parts with multiple fields, additional `SYMATTR` lines as needed (e.g. `SYMATTR SpiceModel ...`).
- Optional `WINDOW <n> <x> <y> <justify> <size>` lines control where a label is drawn relative to the symbol (visual only — safe to omit; LTSpice will use sane defaults if you leave them out). **Those default label positions are part of the symbol's visual footprint, not just the drawn body outline** — `WINDOW 0` positions the `InstName` (e.g. "XU2") and `WINDOW 3` the `Value`/model text, and unless a symbol overrides them these render as their own text block a short distance above and below the symbol respectively. A wire routed straight through that space (e.g. a supply-pin stub going straight up right past where the instance name renders) reads exactly like a wire crossing the symbol, even though it never touches the drawn triangle/outline — treat these label zones as part of the keep-out just like the body itself. If a pin's own straight-line lead would pass through a neighboring label's space, jog sideways *at the pin's own height* (before changing height) to get clear of the label's x-range first, rather than climbing straight through it.

## Getting wires to actually connect: pin offsets

The single biggest way a generated `.asc` ends up looking right but not actually being wired is placing a `WIRE` endpoint near a symbol instead of exactly on its pin. `SYMBOL <part> <x> <y> <rotation>` positions the symbol's *origin*, not its pins — each pin sits at a fixed offset from that origin, and the offset itself gets rotated/mirrored along with the symbol. Guessing "the pin is probably near the top" is exactly what produces the disconnected-looking-connected schematics that plague hand-generated `.asc` files.

**Pin offsets at R0** (verified directly against the `.asy` files shipped in LTSpice's own symbol library — `<Xoffset> <Yoffset>` from the symbol's anchor point):

| Part | Pin | Offset (R0) |
|---|---|---|
| `res` | A / B | `(16,16)` / `(16,96)` |
| `cap` | A / B | `(16,0)` / `(16,64)` |
| `ind` | A / B | `(16,16)` / `(16,96)` |
| `voltage`, `current` | + / − | `(0,16)` / `(0,96)` for voltage; `(0,0)` / `(0,80)` for current |
| `diode` | + (anode) / − (cathode) | `(16,0)` / `(16,64)` |
| `npn`, `pnp` | C / B / E | `(64,0)` / `(0,48)` / `(64,96)` |
| `nmos`, `pmos` | D / G / S | `(48,0)` / `(0,80)` / `(48,96)` |
| `sw` (voltage-controlled switch) | A / B / NC+ / NC− | `(0,16)` / `(0,96)` / `(-48,80)` / `(-48,32)` |
| `OpAmps\\UniversalOpAmp2` (ideal op-amp, see the netlist reference for instantiation) | In+ / In- / V+ / V- / OUT | `(-32,16)` / `(-32,-16)` / `(0,-32)` / `(0,32)` / `(32,0)` |
| `LM741` (National Semiconductor macromodel; only if the user has supplied this exact `.asy`/`.lib` themselves — see the netlist reference) | In+ / In- / V+ / V- / OUT | `(-32,-16)` / `(-32,16)` / `(32,-32)` / `(32,32)` / `(112,0)`. Note: this particular symbol's own `PinName` labels are wrong/misleading (`V-`,`V+`,`VDD`,`VSS`,`Vo`) — wire by this offset table (which follows `SpiceOrder`, the field that actually determines netlist binding), not by what the symbol's labels say. |

**Don't be afraid to rotate a resistor (or other 2-pin part) to fit the routing, rather than forcing everything to stay vertical.** A vertical `res` (R0) is often the wrong choice when it needs to sit inline with a horizontal signal path — it forces an awkward jog before and after. Rotating it R90 makes it horizontal, letting it drop directly into a horizontal run with a straight wire on each side. Transformed pin offsets for a resistor at each rotation (apply the same `(16,16)`/`(16,96)` R0 offsets through the rotation table below, or use these precomputed ones directly):

| Rotation | A offset | B offset |
|---|---|---|
| R0 (vertical) | `(16,16)` | `(16,96)` |
| R90 (horizontal) | `(-16,16)` | `(-96,16)` |
| R180 (vertical, flipped) | `(-16,-16)` | `(-16,-96)` |
| R270 (horizontal, flipped) | `(16,-16)` | `(96,-16)` |

To get the *absolute* pin location for a symbol placed at `SYMBOL <part> <x> <y> <rotation>`, transform the pin's R0 offset `(dx,dy)` by the rotation, then add `(x,y)`:

| Rotation | Transform of `(dx,dy)` |
|---|---|
| `R0` | `(dx, dy)` |
| `R90` | `(-dy, dx)` |
| `R180` | `(-dx, -dy)` |
| `R270` | `(dy, -dx)` |
| `M0` (mirror, then no rotation) | `(-dx, dy)` |
| `M90` | `(dy, dx)` |
| `M180` | `(dx, -dy)` |
| `M270` | `(-dy, -dx)` |

Example: a resistor placed with `SYMBOL res 400 128 R0` has its A pin at `(400+16, 128+16) = (416,144)` and its B pin at `(400+16, 128+96) = (416,224)`. Route every `WIRE` and `FLAG` that connects to that resistor to exactly those coordinates, not to the `(400,128)` anchor point.

For any part not in this table, either look up its actual `.asy` file if you have filesystem access to the LTSpice install (`lib\sym\<part>.asy`, under `PIN <x> <y>` lines) rather than guessing, or fall back to the simplest topology that avoids needing an exact pin lock — e.g. give the part its own short stub wire and tell the user that connection may need a small manual nudge in the GUI, rather than presenting it as fully verified.

## Ground and net labels

- Ground is not a symbol — it's a flag: `FLAG <x> <y> 0`. Place it at the exact endpoint of the wire it grounds.
- A named net label (e.g. `IN`, `OUT`, `5V`, `-5V`) is: `FLAG <x> <y> <net_name>`. Two `FLAG`s anywhere on the sheet with the *same* net name are tied together automatically — no wire has to physically run between them.
- Every `FLAG` must sit exactly on a wire endpoint or a symbol pin coordinate — a flag floating in space with no wire under it won't connect to anything.

**Prefer net-name flags over long wire runs for power rails.** Don't route a supply source's `+`/`-` pins all the way across the sheet to reach every place that needs them — that's exactly the kind of routing that forces multi-corner dogleg detours around other symbols (see the layout method below). Instead, place each supply source off to the side (out of the way of the main signal path entirely), give its output pin a `FLAG ... 5V` (or `-5V`, `VCC`, etc. — whatever name fits) right next to it, and then drop a matching `FLAG ... 5V` directly at each pin elsewhere on the sheet that needs that rail. This keeps the supply sources from cluttering the signal-path area at all and avoids most of the detour-routing complexity that direct wiring creates. Ground can use the same trick (a `FLAG ... 0` at each point that needs grounding, no wire chase back to a single point required) since node `0` is itself just a shared net name.

## Directives and comments on the sheet

```
TEXT <x> <y> <justify> <size> !<spice_directive>
TEXT <x> <y> <justify> <size> ;<comment_text>
```

- A line starting with `!` after the position/justify/size fields is a SPICE directive placed visually on the schematic (`.tran`, `.meas`, `.ac`, `.model`, `.include`, etc.) — this is how directives get into a schematic-driven simulation, since there's no separate netlist file the user is editing directly.
- A line starting with `;` is a plain comment, rendered on the sheet but ignored by the simulator.
- `<justify>` is typically `Left`, `Top`, `Center`, `Right`, etc.; `<size>` is a font size multiplier (2 is the common default).

## A simple, low-crossing layout method

For circuits with more than a handful of parts, don't just guess coordinates — lay them out systematically:

1. Identify the signal path (source → stage 1 → stage 2 → ... → output) and place those parts left to right, each roughly 128-192 grid units apart horizontally.
2. Keep power supply symbols (and other nodes that need to reach far-apart points, like a shared bias rail) **off to the side, away from the signal path entirely**, and connect them with matching net-name `FLAG`s rather than wires (see "Ground and net labels" above) — don't route them physically across/around the rest of the circuit. Feedback/bias components that are local to one stage (a single resistor to a nearby node) can still just sit above or below that stage with a direct wire.
3. Put the ground rail conceptually along the bottom; ground each part directly with its own `FLAG ... 0` (this is just the net-name-flag trick applied to node `0`) rather than routing sideways to a shared point.
4. Keep every wire either purely horizontal or purely vertical, and route through an intermediate point (two `WIRE` lines meeting at a corner) rather than trying to force a diagonal.
5. **Compute every pin's absolute coordinate from the offset table above before writing the `WIRE`/`FLAG` lines that touch it — don't eyeball it from the symbol's anchor position.** This is the difference between a schematic that's actually connected when opened and one that only looks connected. Do this for every symbol in the circuit, including supply/source symbols and multi-pin parts like switches and transistors, not just the passives that are easy to guess right.
6. **Wire clearance rule: routing must stay at least 10 grid spaces (160 units) away from every symbol it isn't connecting to, and from `TEXT` labels — with one exception, the final short segment that actually makes a pin connection.** Compute each placed symbol's bounding box (spanning its pin offsets, per the table above) and pad it by 160 units on every side to get a keep-out zone; no `WIRE` segment may pass through another symbol's keep-out zone except for the unavoidable final approach directly into a pin it's connecting to (that segment is allowed to enter — it has to, to reach the pin). This is a much larger margin than "just don't overlap" — it means components generally need real breathing room between them (plan on 300-500+ units between stages, not the tighter spacing that was fine for a plain crossing check), so budget sheet space accordingly from the start rather than packing things tightly and discovering the clearance doesn't fit. The same clearance applies to `TEXT` label positions and to running parallel/coincident with another wire.
7. **One wire per pin.** A symbol pin (or a `FLAG`-less net point) may have exactly one `WIRE` segment ending at it — never route two or more separate wires to converge directly on the same pin coordinate. If a node needs to reach more than one place (e.g. an op-amp output that feeds both a feedback resistor and the next stage), run a single wire from the pin to a junction point a short distance away, and branch from *that* junction — junctions (plain points where multiple wires meet, not on any symbol's pin) can have as many wires as needed, only pins are restricted. This keeps it visually unambiguous which single lead is actually the pin's own connection.
8. **Every symbol anchor, every `WIRE` endpoint, and every `FLAG` must land on a multiple of 16 in both x and y** (LTSpice's standard component/wiring grid). Don't let intermediate arithmetic produce an off-grid coordinate — round the plan to grid points before writing the file, not after.
9. **Don't place a net-name `FLAG` directly on a voltage/current source's own `+`/`-` pin, or directly on an op-amp's supply pins (`V+`/`V-`, sometimes labeled `VDD`/`VSS` on a given symbol).** A flag sitting exactly on the pin visually collides with the pin's own name label (rendered by the symbol itself right at that point), making it hard to tell the pin's name and the net's name apart. Instead, run a short stub `WIRE` (16-32 units is enough) from the pin out to a nearby point, and put the `FLAG` at the far end of that stub — this still satisfies "one wire per pin" (it's the pin's only wire) while giving the two labels visual separation.
10. **Minimize turns per wire route.** A pin-to-pin connection should use the fewest bends that still keep every segment axis-aligned: a straight single segment when the two pins already share an x or y coordinate, otherwise a single-corner dogleg (two segments). Only add more corners than that when needed to route around another symbol's keep-out zone, text, another wire (rule 6), or to reach a junction point instead of a pin directly (rule 7) — a route with three or more corners when a one-corner path was available is a sign the component placement itself should be adjusted, not that the extra bends are fine. This is also another reason to prefer net-name flags (rule 2) over long-distance wires: a flag needs zero routing at all.
11. If a circuit is dense enough that a clean layout is genuinely hard to guarantee (many feedback paths, differential stages, etc.), say so to the user and lean more on the netlist — it's fine for the `.asc` to be a rougher approximation in that case, as long as you say that's what happened.
12. **For anything beyond a trivial circuit, don't rely on mental math alone to check rules 5-9 and 13 — run the checker.** `scripts/check_asc.py` in this skill takes a `.asc` and its matching `.cir` and verifies all of it: every coordinate a multiple of 16, one wire per pin, no pin left unwired, every flag on a real wire endpoint, each symbol's keep-out rectangle against every `WIRE` segment, label collisions (rule 13), and — most valuable — it derives the netlist from the `.asc` by union-find over the wires and checks that it is a clean bijection with the `.cir`, so the two artifacts provably describe the same circuit.

    ```bash
    python <skill>/scripts/check_asc.py path/to/circuit.asc path/to/circuit.cir
    ```

    It reads the real `.asy` files for pin offsets rather than trusting the table above, so it also fails loudly when a symbol can't be found (see the symbol-search-path note in `SKILL.md`). Point `SYMDIRS` at the right symbol directories for the machine you're on. This is far more reliable than hand-tracing geometry across a dozen components, catches real mistakes a careful manual walkthrough still misses, and is cheap to rerun after each fix.

13. **Rendered label text must not collide: a symbol's `Value` must never overlap its own reference designator (`InstName`), another symbol's labels, or any symbol's drawn body.** LTSpice renders `InstName` at the symbol's `WINDOW 0` position and `Value` at `WINDOW 3` (also `WINDOW 38`/`39` for `SpiceLine`/`SpiceLine2` and `123` for `Value2`), using the `.asy`'s defaults unless the `.asc` overrides them for that instance. Three things make this easy to get wrong:

    - **`WINDOW` coordinates are in symbol space and rotate with the instance**, exactly like pin offsets — so an override that reads fine at `R0` can stack two labels on top of each other once the part is placed `R90` or `R180`. Compute the transformed position with the rotation table above before writing the override.
    - **Justification is remapped by the transform too.** `R180` swaps `Left`↔`Right` and `Top`↔`Bottom`; `R90`/`R270` reorient in ways that are easy to predict wrongly. **Use `Center` for any hand-placed override** — it is the one justification that survives every rotation and mirror unchanged, which makes the resulting box exactly predictable.
    - **A stock symbol's default label positions assume nothing else is nearby.** `res` defaults to `WINDOW 0 36 40` / `WINDOW 3 36 76`, which at `R90` lands both labels right where a horizontal resistor's own lead wires run. Overriding is normal, not a special case. Overrides that pass the label check for an `R90` resistor: `WINDOW 0 -8 56 VBottom` / `WINDOW 3 40 56 VTop`.

    For sizing, budget about 8 coordinate units of line height per unit of the size multiplier and ~5 units of width per character, and leave at least 8 units of clear space between two labels. Size `0` means the field is hidden — that is the idiomatic way to suppress a label you don't want drawn (`WINDOW 39 0 0 Left 0`). **This defect is invisible in the `.asc` source** — every coordinate looks perfectly reasonable, and the collision only appears once the file is opened — so it has to be checked geometrically by rule 12's script, never by reading the file.
