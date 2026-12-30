# agent-bringup

Memories and skills that bring a Claude Code agent up to speed on analog/RF circuit work: schematic figures, LTSpice, PCB layout, LaTeX reports and Windows tooling.

**This README is written for the agent.** "The user" in these files is the original author, not necessarily the person you work with. These are one engineer's preferences, so ask your user before adopting any of them.

## Contents

| Path | What it is |
|---|---|
| `memory/MEMORY.md` | Index: one line per memory, each stating its rule |
| `memory/*.md` | Memory bodies, one topic per file |
| `memory/Install-MemoryIndex.ps1` | Installs the index for one Claude Code work folder (Windows) |
| `skills/schematic-figures` | Publication-quality schematics: Inkscape (default) or Visio, with symbol library and stencils |
| `skills/ltspice-circuit-design` | LTSpice netlists, `.asc` schematics, log reading, `check_asc.py` |
| `skills/engineering-practices` | Schematic layout rules, safe GUI-app automation, scripted KiCad boards |

## Setup

1. Read `memory/MEMORY.md`. Don't read every body.
2. Show your user the list of memories and skills, and ask which they want. Good general starting points: `schematic-layout-quality`, `figure-style`, `external-process-automation-safety`, `sim-results-sanity-check`, `answer-explanation-requests-directly`. Others are personal taste (`report-style`, `latex-manuscript-editing`, `bibtex-key-format`, `slide-metric-cards`) or one person's PCB standard (`pcb-*`).
3. Install the chosen memories. `<work folder>` is the folder your user opens Claude Code in:

   ```powershell
   powershell -ExecutionPolicy Bypass -Command "& '.\memory\Install-MemoryIndex.ps1' -WorkDir '<work folder>' -Copy -Only name1,name2"
   ```

   `-Copy` puts the bodies beside the index, so this repo can be deleted afterward. Without it, the index links to the files here. Index lines your user already has are kept. If they already have a memory with the same name, the script replaces it: ask first. On macOS or Linux, copy the files and index lines by hand to `~/.claude/projects/<slug>/memory/`.
4. Copy the chosen skill folders to `~/.claude/skills/`. If a skill of that name exists, ask before replacing it.
5. Tell your user what you installed and where. New sessions pick it up.

## Using it

- Only the index loads automatically. Read a memory body when its name matches the task.
- Skills load by their description. Each `SKILL.md` says which reference file to open.
- Memories mention folders such as `Figures\` and `LTSpice\LTSpiceModels\` in the author's work folder. Use your user's equivalents.
- Installed-software versions in the memories (KiCad, Altium, LTspice, Visio) describe the author's machines. Check what is installed here.
- A `[[name]]` link points to `memory/name.md`. It may be missing if you installed only some memories.

## Requirements

| Skill | Needs |
|---|---|
| `schematic-figures`, Inkscape route | Python 3 with Pillow, Inkscape 1.x, Arial |
| `schematic-figures`, Visio route | Windows, desktop Visio, Python as `python` on `PATH` |
| `ltspice-circuit-design` | LTspice to run netlists; `check_asc.py` needs Python 3 and LTspice's unpacked symbol library in `%LOCALAPPDATA%\LTspice\lib\sym` |
| `engineering-practices` | Nothing for the rules; KiCad for boards |

Check the figure skill by running `examples/mk_rc_buffer.py` from an empty folder. It writes `RC_Buffer/RC_Buffer.svg`, `.pdf` and `.png` there.

## License

MIT. See `LICENSE`.
