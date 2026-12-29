# ClaudeSymbols.svg

Size is w x h in pt, unrotated. Pins: name(outward direction). Symbols with no pins are decorative or must be wired to their drawn geometry by hand.

## Changing the library

- One reusable symbol, no Visio: add `<symbol id="..." viewBox="0 0 w h" data-pins='[{"name":"in","x":0,"y":9,"dir":"left"}]'>` to `assets/ClaudeSymbols.svg` (pt, y down, body stroke 1.5, pins exactly on the drawn lead ends). A rebuild from Visio overwrites it, so also add it to the stencil when Visio is available.
- Full rebuild (needs Visio): the library is generated from `assets/ClaudeStencil.vssx`, which `scripts/build_claude_stencil.ps1` builds from `assets/BaseStencil.vssx` (the build only reads that one). Then run `scripts/export_svg_symbols.ps1` and `scripts/build_svg_symbols.py`.
- Verify: place the symbol at rot 0/90/180/270, dot every returned pin, look at the PNG.
- To use it by hand in Inkscape, copy it to `%APPDATA%\inkscape\symbols\` (Ctrl+Shift+Y).
- After any change copy it to the figures folder and that symbols folder too.
- Known gap: Dflop loses its "D" label (Visio export bug).

## Symbols

| id | size (pt) | pins |
|---|---|---|
| GND2 | 9.0 x 10.5 | - |
| GND | 9.0 x 9.0 | 1(up) |
| VDD | 13.5 x 12.1 | 1(down) |
| res | 18.0 x 9.0 | 1(left), 2(right) |
| cap | 9.0 x 18.0 | 1(down), 2(up) |
| ind | 27.0 x 8.3 | 1(right), 2(left) |
| Diode | 13.5 x 18.0 | anode(down), cathode(up) |
| Diode2 | 13.5 x 18.0 | anode(down), cathode(up) |
| Antenna | 9.0 x 9.0 | - |
| Switch | 18.0 x 9.7 | 1(left), 2(right) |
| Switch_2 | 16.7 x 9.5 | - |
| sine | 8.4 x 8.4 | - |
| current_source | 9.0 x 9.0 | - |
| VDC | 9.2 x 8.6 | plus(up), minus(down) |
| Inoise | 9.1 x 9.1 | - |
| gm_120 | 12.5 x 12.5 | - |
| VNoise | 18.0 x 18.0 | - |
| Q-select | 9.0 x 9.0 | - |
| Node | 10.1 x 4.5 | 1(left) |
| Dot | 2.2 x 2.2 | - |
| Master_187 | 4.5 x 4.5 | - |
| Master_192 | 5.8 x 5.6 | - |
| VNoise_alt | 10.1 x 10.7 | - |
| NMOS | 14.2 x 14.2 | gate(left), drain(up), source(down) |
| NMOS2 | 17.5 x 18.0 | gate(left), drain(up), source(down) |
| PMOS | 14.2 x 14.2 | gate(left), drain(up), source(down) |
| NMOS3 | 18.0 x 27.0 | - |
| PMOS2 | 17.5 x 18.0 | gate(left), source(up), drain(down) |
| NPN | 18.6 x 27.0 | base(left), collector(up), emitter(down) |
| PNP | 18.1 x 27.0 | base(left), collector(up), emitter(down) |
| TGate | 32.2 x 23.0 | - |
| Slices | 218.0 x 63.8 | - |
| Dflop | 29.2 x 27.0 | - |
| LowPass | 20.2 x 18.0 | in(left), out(right) |
| Mixer | 18.0 x 18.0 | - |
| Amp | 18.0 x 18.0 | out(right), in(left), in_plus(left), in_minus(left), hf(up) |
| DiffAmp | 30.5 x 28.4 | out(right), in_plus(left), in_minus(left) |
| INverter | 20.5 x 18.0 | - |
| VGA | 22.5 x 20.2 | - |
| Comp | 31.5 x 29.1 | - |
| ADC | 14.2 x 11.3 | - |
| ADC2 | 20.2 x 18.0 | - |
| AND | 22.5 x 18.0 | - |
| OR | 22.5 x 18.0 | - |
| Summation | 11.2 x 9.0 | - |
| LNTA | 9.0 x 11.2 | - |
| Phase_Shift | 18.0 x 9.0 | - |
| dP | 17.2 x 9.3 | - |
| dt | 13.8 x 9.9 | - |
| jump | 3.4 x 13.5 | - |
| squarewave | 132.8 x 13.5 | - |
| SmallSine | 8.5 x 5.7 | - |
| dotdot | 20.2 x 3.8 | - |
| Coupler | 18.0 x 27.0 | - |
| photon | 16.2 x 2.4 | - |
| MZI | 114.8 x 33.8 | phase(up) |
| Laser | 36.0 x 31.5 | - |
| Master_166 | 15.2 x 13.5 | - |
| DiffAmpM | 30.5 x 28.4 | out(right), in_plus(left), in_minus(left) |
| Pad | 10.8 x 10.8 | 1(up) |
| PadThru | 10.8 x 10.8 | left(left), right(right) |
| Block | 21.6 x 13.0 | left(left), right(right), top(up), bottom(down) |
| SwitchOpen | 18.0 x 9.7 | 1(left), 2(right) |
| SwitchClosed | 18.0 x 1.4 | 1(left), 2(right) |
| VDCsym | 14.4 x 14.4 | plus(up), minus(down) |
| VACsym | 14.4 x 14.4 | plus(up), minus(down) |
| Inv | 22.3 x 30.2 | in(left), out(right), vdd(up), vss(down) |
| Buf | 18.7 x 30.2 | in(left), out(right), vdd(up), vss(down) |
| NMOS4 | 21.6 x 18.0 | gate(left), drain(up), source(down), body(right) |
| PMOS4 | 21.6 x 18.0 | gate(left), source(up), drain(down), body(right) |
