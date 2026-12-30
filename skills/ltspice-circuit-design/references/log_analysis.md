# Reading LTSpice .log Output

After the user runs a simulation in the GUI (Simulate > Run), LTSpice writes a `.log` file next to the schematic/netlist. The user usually pastes you its contents, or just the `.meas` lines. This reference covers the real, verified format of that output plus the standard SPICE convergence errors you'll see reported against it.

## Header

Every `.log` starts with boilerplate that's safe to skip past — version, circuit path, start time, solver settings:

```
LTspice 24.1.0 for Windows
Circuit: C:\path\to\file.cir
Start Time: ...
solver = Normal
Maximum thread count: 12
tnom = 27
temp = 27
method = modified trap
.OP point found by inspection.
Total elapsed time: 0.113 seconds.

Files loaded:
C:\path\to\file.cir
```

`.OP point found by inspection` / `Direct Newton iteration for .op point succeeded` mean the DC operating point (the starting condition every `.tran` needs) was found cleanly — a good sign. If this step itself fails, everything after it fails too (see Convergence failures below).

## `.meas` results

Each `.meas` directive prints one line, in this exact form (verified against a real run):

```
vout_pk: MAX(V(out))=0.861999928951 FROM 0 TO 0.005
vout_avg: AVG(V(out))=0.00900871474566 FROM 0 TO 0.005
f_3db: V(out)=V(in)*0.7071 AT 1024.33093554
```

Pattern: `<result_name>: <expression restated>=<value> [FROM <t1> TO <t2> | AT <x>]`. Parse it as `name: value` — the middle restates the `.meas` line itself and can be ignored once you know which measurement it is. Relate the number back to what the user asked for (is it in the right ballpark for the component values in the netlist? A 1k/100n RC low-pass should show a 3dB point around 1.6kHz, for example — if the number the user shares is wildly different from what the values imply, say so, since it usually means a topology or units mistake in the netlist rather than a real answer).

If a `.meas` line is simply **missing** from the log even though it was in the netlist, that almost always means its trigger condition was never met during the simulated time window (e.g. a `WHEN`/`RISE=` condition that never occurs) — tell the user to check the condition or extend the simulation time, don't assume it's a tool problem.

## Warnings

A warning doesn't stop the simulation but flags something the user should look at:

```
WARNING: Node b is floating.
```

A floating node (connected to only one thing, or with no DC path to ground) means part of the circuit has no defined voltage — LTSpice will often still solve it, but the result at that node is meaningless. Check the netlist/schematic for a missing connection or a component that should tie that node elsewhere.

Other common warnings worth knowing: `WARNING: Diode ... has no ... model` type messages point at a missing or misspelled `.model`/library reference — check spelling and that any `.include`/`.lib` line points at a real file.

## Convergence failures

These stop the simulation and are the most common thing users paste in confused. LTSpice/SPICE's wording is terse — translate it into what's physically wrong rather than just repeating the message:

- **"Time step too small"** — the solver can't take a small enough step to satisfy accuracy near some event (a very fast edge, a discontinuity, an unrealistic instantaneous transition). Usual fixes: add a small realistic rise/fall time to pulse sources instead of `0`, add a tiny parasitic resistance/capacitance to break an ideal switch or ideal-source loop, or loosen `.options reltol`/`trtol` only as a last resort.
- **"Singular matrix"** — the circuit's equations have no unique solution: usually two voltage sources directly forcing conflicting voltages on the same node, an inductor loop or voltage-source loop with no resistance in it, or a node with genuinely zero connections. Look for a short between two different sources, or a component that got wired to the wrong node.
- **"gmin stepping failed" / "...did not converge"** during the initial operating-point search — the DC bias point itself couldn't be found. Common with feedback circuits (op-amps, regulators) started far from their eventual operating region. Adding `.ic` initial conditions on key nodes, or a `.op` line with reasonable guesses, often gets the solver a usable starting point.
- **Two vendor models converge alone but not together.** If the first stage drives the second one way, split the deck: run stage 1 into a resistor equal to stage 2's input, export its output, and replay it in stage 2 with `PWL file=<name>.txt`. For AC, multiply the two responses. This is invalid when stage 2 feeds back to stage 1. Drop repeated time points before writing the file, because duplicate PWL timestamps make the run fail.
- **Stalls when an op-amp output clips:** try `.options method=gear`.
- **"Less than 2 connections"** — a node only has one component pin on it (a genuinely unconnected pin, not just a floating net) — check for a typo in a node name that silently created a new, unintended node.

When relaying a fix to the user, tie it back to their actual netlist/schematic (name the specific node or component) rather than giving the generic advice above verbatim — the generic categories here are for you to recognize the failure mode, not to paste back unmodified.
