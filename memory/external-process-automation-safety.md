---
name: external-process-automation-safety
description: "Never kill a process by name - stop only PIDs Claude spawned, confirm they actually died, and check a possibly-hanging command early instead of waiting out a timeout"
metadata:
  type: feedback
  pinned: true
---

When Claude launches an external app (LTSpice batch run, Visio COM, etc.):
- **Never kill by name** (`Get-Process LTspice | Stop-Process`); the user often has their own instance open with unsaved work. Stop only Claude's PIDs: `Start-Process -PassThru`, or for COM a before/after PID snapshot diff.
- **Verify cleanup:** `Quit()` can be a no-op (Visio 2016 leaked 15 orphans). Poll Claude's PIDs until gone; force-stop only those. Fix the root cause, not a janitor sweep.
- **Catch hangs early:** short timeouts and polling, not one 30-45 s `-Wait` (an LTSpice `.asc` batch run once opened the GUI and hung unnoticed).

**Why:** each rule followed a real incident (name-kill of LTspice; a drawing open in the user's Visio during automation).

**How to apply:** read `engineering-practices` skill `references/process-automation-safety.md` before scripting any external app.
