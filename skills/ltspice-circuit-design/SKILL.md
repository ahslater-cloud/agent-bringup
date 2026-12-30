---
name: ltspice-circuit-design
description: Build, analyze, and debug SPICE circuits for LTSpice — writes plain-text netlists (.cir) as the reliable source of truth plus a best-effort visual schematic (.asc), reads and explains existing .asc/.cir/.net files, and interprets LTSpice .log output (measurement results, convergence errors, warnings) after the user runs the simulation themselves in the LTSpice GUI. Use this whenever the user mentions LTSpice, SPICE, a netlist, a schematic file, or asks to design/build/simulate/debug a specific circuit — filters, amplifiers, power converters, oscillators, rectifiers, sensor front-ends, etc. — even if they don't say "LTSpice" by name. Also use it when the user pastes in LTSpice .log output, error messages like "time step too small" or "singular matrix", or asks what a .meas result means.
---

# LTSpice Circuit Design

## How the user works with LTSpice

The user personally runs LTSpice through its **graphical interface** — that's their habit, not a restriction on you. Every circuit file you generate or edit should be **verified by actually running it** before you hand it over, so the user never discovers a broken file (bad node reference, duplicate subcircuit, convergence failure) that you could have caught yourself.

- Before delivering any new or edited `.cir` file, batch-run it: `LTspice.exe -b <file>` (find the install path if you don't already know it, typically under `%LocalAppData%\Programs\ADI\LTspice\LTspice.exe`). This writes a `.log` file next to it — read the log for errors and warnings (see `references/log_analysis.md`) before saying the file is ready. This exits cleanly within a second or two.
- **Only batch-verify the `.cir`, never the `.asc`.** Running `-b` (or `-netlist`) on a `.asc` launches LTSpice's full GUI shell rather than a true headless run: it never writes a `.log`, it does not exit on its own, and it can leave stray files (e.g. an auto-created blank `Draft1.asc`) behind. Worse, **it can silently rewrite the `.asc` you just generated** — an observed run reordered every `WIRE` line into LTSpice's canonical order and nudged hand-placed `WINDOW` label offsets to off-grid values (`88 48` became `74 72`), which pushed two labels into overlapping each other. It also pops a modal dialog on any unresolved symbol, which lands in the user's face. Verify the `.cir` (fast, reliable, writes a real log) and check the `.asc` geometrically with `scripts/check_asc.py` — that script derives the netlist from the `.asc` and proves it matches the `.cir`, which is stronger evidence than a GUI run would give you anyway.
- **Custom `.asy` symbols must sit where LTSpice will actually look for them.** LTSpice searches the schematic's own directory and its stock `lib\sym`, and *nothing else* unless a symbol search path has been configured (LTSpice 24 keeps preferences under `HKCU\Software\Analog Devices Inc.\LTspice`; if only `Version` and `Path` are present, no search path is set). A `.asc` that says `SYMBOL LF411C ...` while `LF411C.asy` lives in some other model folder opens with a "Couldn't find symbol(s)" dialog. Either copy the needed `.asy` files next to the `.asc` (works with zero configuration) or tell the user to add their model folder to the symbol search path — but check before delivering, don't assume.
- If the run reports an error, fix the file and re-run — don't hand over something you haven't confirmed simulates cleanly. It's fine to iterate a few times.
- **Never clean up a lingering LTSpice process by killing every process named `LTspice`.** The user may have their own separate LTSpice session open with unsaved work, and a name-matched kill (`Get-Process LTspice | Stop-Process`) can't tell that apart from a process you launched — it will destroy their work with no warning. Instead, always launch verification runs in a way that captures the specific process ID (e.g. PowerShell's `Start-Process ... -PassThru`), and if you ever need to stop something because it's hanging, stop only that exact PID, never a bare name match. New instances of LTSpice can coexist fine, so there's no need to kill anything you didn't personally start.
- Delete (or otherwise don't leave clutter from) the `.log`/`.raw`/`.op.raw`/`.log.raw`/`.net` files this verification step produces — unless the user would find them useful, they're your scratch output, not part of the deliverable.
- This verification step is yours to do; it doesn't change how the user works. Still end a circuit-generation task by telling the user, in plain terms, how to open and run the file themselves for their own purposes (viewing plots, tweaking values): which file to open, and that LTSpice runs a simulation via **Simulate > Run** (or the Run toolbar button / spacebar) once it's open.

## Two artifacts, one source of truth

When asked to build a circuit, produce **both**:

1. **A `.cir` netlist** — plain SPICE text. This is the source of truth: reliable, easy to get exactly right, and LTSpice can open and run it directly with no schematic needed (File > Open, then Run). See `references/spice_netlist_syntax.md` for LTSpice's netlist syntax, component prefixes, sources, and directives (`.tran`, `.ac`, `.dc`, `.op`, `.meas`, `.model`).
2. **A best-effort `.asc` schematic** — a visual drawing generated *from* the netlist, matching what the user is used to looking at in the GUI. Coordinate-based schematic placement is inherently more error-prone than writing text, so treat the `.asc` as a convenience, not the authority — if the two ever seem to disagree, the netlist is correct. See `references/asc_schematic_format.md` for the wire/symbol/flag syntax, a table of *verified* pin offsets for common parts, and a layout method — **always compute wire/flag endpoints from that pin-offset table rather than guessing near a symbol**, since a wire that's merely close to a pin looks fine in the text but won't actually connect when LTSpice opens it.

If the user only wants one of the two (e.g. "just give me a netlist" or "I want to see it as a schematic"), skip the other — don't produce both out of habit.

If the user's request is a quick one-off calculation-style question ("what's the cutoff frequency of a 1k/100nF RC filter") and doesn't actually call for a file, just answer it — don't manufacture circuit files nobody asked for.

## Writing a good netlist

- Use realistic, standard component values (E12/E24 series for R/C where it matters) unless the user gives exact values.
- Reach for LTSpice's built-in library parts and models by name rather than inventing a `.model` from scratch, unless the user is modeling a specific real part with known parameters.
- Add `.meas` directives for whatever the user actually cares about (peak voltage, bandwidth, THD, settling time, efficiency, ripple, etc.) rather than leaving them to eyeball a plot — this is what makes the `.log` file useful after they run it. See the measurement examples in `references/spice_netlist_syntax.md`.
- Pick an analysis directive (`.tran`, `.ac`, `.dc`) that actually answers the user's question — a frequency-response question needs `.ac`, a transient/startup question needs `.tran`, a sweep needs `.dc`. State which one you chose and why if it's not obvious.
- Comment nontrivial value choices in the netlist (`*` line comments) — e.g. why a particular RC combination, why a compensation network has those values — since the user will be reading this file directly in the GUI.

## Analyzing or debugging an existing design

When the user hands you an existing `.asc` or `.cir`/`.net` file:

- Read it directly — both formats are plain text (see the two reference files for how to parse them).
- For an `.asc`, reconstruct the topology from the `WIRE`/`SYMBOL`/`FLAG` entries — don't try to interpret the coordinates as anything meaningful beyond connectivity and rough layout.
- When explaining a circuit, describe it functionally (what each stage does, signal path, feedback paths) rather than just restating the component list.
- When debugging, look for the usual suspects first: missing ground reference (node `0`), floating nodes, wrong component orientation implied by connectivity, a feedback loop with the wrong sign, unrealistic component values, or a mismatched analysis directive for the question being asked.

## Interpreting simulation results

The user will typically paste you the contents of the `.log` file after running a simulation (Window menu or the `.log` tab in LTSpice shows this), sometimes just the `.meas` result lines. Read `references/log_analysis.md` for:

- The plain-text format of `.meas` results and how to relate them back to the circuit.
- Common warnings/errors (convergence failures, "time step too small", singular matrix, gmin stepping messages) and what circuit change actually fixes each one — LTSpice's error text is often cryptic to newcomers, so translate it into what's physically wrong with the circuit, not just what to type.

**Offsets belong in loop simulations.** For a servo, integrator or bias loop, add the worst input-referred and output-referred offsets, with both signs, and compare them with the largest signal the sensor or driver can deliver. A loop that locks with ideal parts can fail to lock when offset uses up that range.

**Sanity check every result against the component parameters before interpreting it**. For each part in the signal path, list its datasheet ratings (bandwidth, frequency range, voltage/current limits) and the range its model was fitted or validated over (e.g. a lumped transformer fitted to datasheet insertion loss up to its rated frequency). Any feature of the result that relies on a part outside that range (a peak, a pole, a gain) is invalid: say so, give the valid range, and do not explain or quote that feature. Also judge a response against what the circuit must do, not against the signal band: a response need not cut off because the signal ends.

If the user instead pastes raw waveform data (an exported trace, a `.raw`-derived text file), read it as a table of time/frequency vs. signal values and analyze or plot from that directly.
