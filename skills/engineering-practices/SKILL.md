---
name: engineering-practices
description: Cross-tool standing practices accumulated from hands-on engineering work with this user - covers (1) schematic/diagram layout quality (clearance from symbols, grid alignment, one wire per pin, rotating parts to fit - applies to LTSpice, Visio, or any other diagramming tool), (2) safety rules for automating external GUI applications via CLI or COM (LTSpice, Visio, etc.) - tracking exactly which process you spawned, verifying cleanup actually happened, catching hangs quickly, and (3) scripted KiCad schematic/PCB generation. Consult this whenever generating a schematic or circuit diagram in any tool, whenever launching or automating an external application programmatically, or whenever generating a KiCad schematic or board from a script.
---

# Engineering Practices

Three related but distinct bodies of practice, each in its own reference file. Read the one that's relevant to the task at hand — you don't need all three for most tasks.

## When to use which reference

- **Drawing or editing a schematic/circuit diagram** in any tool (LTSpice `.asc`, Visio `.vsdx`, or anything else with symbols and wires) → read `references/schematic-layout-quality.md` before placing a single symbol. This is the most detailed and most consistently under-followed of the three; skipping it produces diagrams that are electrically fine but visually wrong in ways the user has repeatedly had to catch by hand.
- **Launching or scripting an external GUI application** (LTSpice batch runs, Visio COM automation, or similar) for verification or automation purposes → read `references/process-automation-safety.md` first. The mistakes this covers (killing the wrong process, assuming a leak was cleaned up, letting a hang sit unnoticed) are easy to make and have real consequences — they've each happened at least once.
- **Generating a KiCad schematic or PCB** → read `references/kicad-pcb-generators.md`; it describes how the existing generators are built.

## Why these are separate from an ordinary task instruction

Each of these was learned the hard way — as an explicit correction after something went wrong or looked wrong — across multiple sessions and multiple tools. They're collected here rather than duplicated inside every tool-specific skill (like `ltspice-circuit-design` or `schematic-figures`) so the lesson only has to be written once and stays consistent everywhere it applies. If you're building or updating a tool-specific schematic-generation skill, point it at `references/schematic-layout-quality.md` rather than re-deriving the same rules independently.
