# LTSpice Netlist Syntax Reference

A `.cir` (or `.net`) file is a plain-text list of component and directive lines. LTSpice opens these directly (File > Open) and runs them with no schematic required. Node names are arbitrary strings; node `0` is always ground and every circuit needs at least one connection to it or the simulation won't run.

A minimal file:

```
* RC low-pass filter, fc = 1.6kHz
V1 in 0 SIN(0 1 1k)
R1 in out 1k
C1 out 0 100n
.tran 5m
.meas TRAN vout_pk MAX V(out)
.backanno
.end
```

`.end` and `.backanno` are optional for a bare netlist run — include `.end` for clarity but don't worry if a reference example omits it. Lines starting with `*` are comments; `;` starts an inline comment after a directive.

## Component prefixes

| Prefix | Component | Syntax |
|---|---|---|
| R | Resistor | `R<name> n1 n2 value` |
| C | Capacitor | `C<name> n1 n2 value [IC=initial_voltage]` |
| L | Inductor | `L<name> n1 n2 value [IC=initial_current]` |
| V | Voltage source | `V<name> n+ n- value_or_function` |
| I | Current source | `I<name> n+ n- value_or_function` |
| D | Diode | `D<name> anode cathode model_name` |
| Q | BJT | `Q<name> collector base emitter [substrate] model_name` |
| M | MOSFET | `M<name> drain gate source [bulk] model_name` |
| J | JFET | `J<name> drain gate source model_name` |
| X | Subcircuit instance | `X<name> n1 n2 ... subckt_name [params]` |
| K | Mutual inductance/transformer coupling | `K<name> L1 L2 coupling_coefficient` |
| E | Voltage-controlled voltage source | `E<name> n+ n- nc+ nc- gain` |
| G | Voltage-controlled current source | `G<name> n+ n- nc+ nc- gain` |
| B | Arbitrary behavioral source | `B<name> n+ n- V=expr` or `I=expr` |

Values accept SI suffixes: `T G Meg k m u n p f` (note: `M` alone means milli in SPICE — always write `Meg` for mega, e.g. `1Meg` not `1M`, or it's read as 1 milliohm).

## Independent source functions (used as the value field on a V or I line)

- `SIN(Voffset Vamp freq [delay] [damping] [phase] [cycles])`
- `PULSE(V1 V2 delay rise fall width period [ncycles])`
- `PWL(t1 v1 t2 v2 ...)` — piecewise linear
- `EXP(V1 V2 td1 tau1 td2 tau2)`
- DC value alone: just a number, e.g. `V1 vcc 0 5`
- For `.ac` analysis, add an AC magnitude/phase: `V1 in 0 AC 1 0 SIN(0 1 1k)` (the AC token is what `.ac` sweeps; the time-domain function, if any, is what `.tran` uses)

## Analysis directives

- `.op` — operating point (DC bias) only.
- `.tran <tstep> <tstop> [tstart] [tmaxstep]` — time-domain simulation. `tstep` is just a suggested print interval, not the solver step.
- `.ac <oct|dec|lin> <points> <fstart> <fstop>` — frequency sweep; every source needs an AC magnitude for this to show anything.
- `.dc <src> <start> <stop> <step> [src2 start2 stop2 step2]` — sweep a source's DC value (or a parameter), optionally nested for a second source.
- `.noise V(out) Vsrc <oct|dec|lin> points fstart fstop` — noise analysis.
- `.step param <name> <start> <stop> <step>` or `.step param <name> list v1 v2 v3` — re-run the analysis for a range/list of a parameter value; combine with `{paramname}` used as a component value.

## Measurements (`.meas`)

`.meas` results print into the `.log` file as plain text after a run — this is the cheapest way to get a specific number back out without reading a plot. Syntax:

```
.meas <analysis_type> <result_name> <function> ...
```

Examples:

```
.meas TRAN vout_max MAX V(out)
.meas TRAN vout_min MIN V(out)
.meas TRAN t_settle WHEN V(out)=4.95 RISE=1
.meas AC gain_db FIND V(out)/V(in) AT 1k
.meas AC f_3db WHEN V(out)=V(in)*0.7071 FALL=1
.meas TRAN period TRIG V(out)=2.5 RISE=1 TARG V(out)=2.5 RISE=2
.meas TRAN duty PARAM 100*ton/period
```

`analysis_type` must match the directive that produced the data (`TRAN`, `AC`, `DC`, `OP`). Common functions: `MAX`, `MIN`, `AVG`, `RMS`, `PP` (peak-to-peak), `FIND ... AT`, `WHEN ... RISE=n|FALL=n|CROSS=n`, `TRIG ... TARG ...` (measures the time/value between two trigger conditions — useful for period, propagation delay, rise time), `PARAM` (a computed expression from other `.meas` results).

## Models and subcircuits

- Reach for LTSpice's bundled standard library parts (`NPN`, `PNP`, `diode`, `NMOS`, `PMOS`, generic op-amp models like `UniversalOpAmp2`, or real manufacturer parts like `LM358`, `OPA2277`) by name rather than writing a `.model` card from scratch — LTSpice's library already has these.
- Only write a `.model` line yourself when the user is asking you to model specific known parameters, e.g.:
  `.model D1N4148 D(IS=2.52n RS=0.568 N=1.752 CJO=4p)`
- To use a manufacturer subcircuit that isn't in the default library, reference it with `.include <path.lib>` or `.lib <path.lib>` at the top of the netlist and tell the user where to get the file — don't invent subcircuit internals for a real commercial part.

### Check a vendor model before using it

Run the part alone in a small deck and compare with its datasheet before building on it:

- **Gain and polarity** at two or three points of its range. Vendor models written for PSpice can load without an error and still be wrong: LTspice has misread a multi-input `POLY(2)` source line and returned a gain far too high with inverted sign. Replace such a line with an equivalent `B` source and note the change in the `.lib`.
- **Input impedance.** Models may put a low resistance across an input that the datasheet lists as megohms. It loads any series resistor. Correct it in a wrapper `.subckt` and leave the vendor's subcircuit as it is.
- **What the model leaves out.** Many omit input and output offset, noise, or supply current. Read the header, then calculate the missing terms from the datasheet and label them "calculated", not "simulated".

### Decks for integrators and slow loops

- **Open-loop AC of a true integrator:** it has no DC feedback, so the output rails at the operating point. Put a very large inductor (`1G`, with some `Rser`) from output to inverting input. It closes the loop at DC only.
- **Transient:** hold the capacitor in reset with a switch until the bias settles, then release it. `.ic` on the output also works.
- **Stepping several parameters together:** `.step param n list 1 2 3` with `.param A=table(n,1,a1,2,a2,3,a3)`, one table per parameter.

### Ideal op-amp: UniversalOpAmp2

For any circuit that just needs "an op-amp" rather than a specific real part, LTSpice bundles an ideal single-pole op-amp subcircuit (`level2`, in `UniversalOpAmp2.lib`) — reach for this instead of inventing behavioral op-amp equations. Verified directly against the shipped `.lib`/`.asy` files (pin order matters — get this wrong and the feedback polarity or supply pins land on the wrong node):

```
X<name> <in+> <in-> <v+> <v-> <out> level2 Avol=1Meg GBW=10Meg Slew=10Meg Ilimit=25m Rail=0 Vos=0 En=0 Enk=0 In=0 Ink=0 Rin=500Meg
.lib UniversalOpAmp2.lib
```

Pin order is **In+, In-, V+, V-, OUT** (5 nodes, in that order) — not the In+/In-/OUT/V+/V- order some other simulators use. `.lib UniversalOpAmp2.lib` (bare filename, no path) resolves automatically since it ships in LTSpice's own library search path. The parameters shown are the part's own defaults (`Avol`=open-loop gain, `GBW`=gain-bandwidth product, `Slew`=slew rate, `Rail=0`=rail-to-rail output, `Vos`=input offset voltage) — override individual ones inline to model a specific op-amp's real datasheet numbers, or drop them entirely to fall back to the same defaults.

A unity-gain buffer is the minimal case: tie `in-` directly to `out` (no feedback resistors needed) — `XU1 in out vcc vee out level2 ...`.

## Ground and units sanity checks

- Every circuit needs a node `0` (ground) reference somewhere, or LTSpice will refuse to solve it.
- Double-check unit suffixes on values you generate — `10meg`, `10Meg`, and `10M` are not all interpreted the way a human would expect; `Meg` is the only way to write mega, and bare `M` means milli.
