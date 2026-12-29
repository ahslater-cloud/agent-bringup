# KiCad schematic / PCB generators

Python generators Claude has written for the user's boards (look in the board's own project folder). Toolchain rules (Altium import format, KiCad version checks) are in the `pcb-kicad-toolchain` memory; layout style in `pcb-layout`.

- **The template**: self-contained footprints/symbols, own `check.py` and `drc_render.py`. Stays in KiCad (not going to Altium).
- (Techniques, no longer kept as a script) KiCad 6 schematic for Altium AD23 import: `design.py` (parts + pin->net table), `gen_sch.py` (library-symbol copy + `v6()` down-conversion helpers), `gen_sch_wired.py` (drawn sheet: explicit placement in 1.27 mm units, orthogonal wires, power symbols, auto wire-splitting + junctions; field angle = rot % 180 so rotated parts read horizontally), `check_netlist.py` (kicad-cli netlist vs design table as pin sets; writes BOM + netlist CSV).
- A second board adds `gen_pcb.py` (KiCad 9 `.kicad_mod` -> v6 footprint converter, bottom-side flip, net names from the kicad-cli netlist so schematic parity passes) and custom symbols/footprints. Order: `gen_sch.py` -> `check.py` (exports .net) -> `gen_pcb.py`.

KiCad 6 s-expression details: version 20211123, `symbol_instances`, `(id n)` on properties, bare `hide`. Verify with `kicad-cli sch erc` / `sch export netlist`; "library not in configuration" warnings are expected (symbols embedded).
