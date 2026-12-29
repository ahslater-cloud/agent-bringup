---
name: windows-toolchain-gotchas
description: "This PC: run Python as py -3 (python is a Store stub); pdflatex can't overwrite an open PDF (-jobname); no backslash code via Bash heredoc; PS 5.1 needs -Encoding utf8; PS vars case-insensitive"
metadata:
  type: reference
---

- **Python:** `py -3` (bare `python`/`python3` are Microsoft Store stubs). `py -I` drops the script dir from `sys.path` and ignores `PYTHONIOENCODING`; set `PYTHONIOENCODING=utf-8` for scripts printing Unicode.
- **pdflatex:** fails when the user has the PDF open in a viewer. Build with `-jobname=<other>` and move/rename once closed; don't report it as an error.
- **Bash heredocs mangle backslashes** in Python/LaTeX source (`\u`, `\i`, `\n`, `\r`, `\t`, `\b` escapes and paths). Write such files with Write/Edit.
- **PowerShell 5.1:** `Get-Content`/`Set-Content` mangle UTF-8 unless given `-Encoding utf8`.
- **PowerShell variable names are case-insensitive** (and `$x` can clobber `$script:x`): `$s` vs `$S`, `$leads` vs `$script:leads` each broke a script.

**Why:** each one has come up repeatedly.

**How to apply:** any scripting or LaTeX build on this machine.
