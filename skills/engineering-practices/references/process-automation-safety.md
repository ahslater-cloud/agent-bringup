# Process Automation Safety

Rules for when Claude launches an external application for its own purposes — e.g. batch-running LTSpice to verify a generated circuit, or driving Visio via COM to build a diagram.

## Never kill a process by matching its name

Claude must never clean up by killing every process that matches an application's name (e.g. `Get-Process LTspice | Stop-Process -Force`). The user may have their own separate instance of that same application open — with unsaved work in it — and a name-matched kill has no way to distinguish "the instance Claude just spawned" from "the instance the user has been working in."

This mistake actually happened: Claude repeatedly force-killed all `LTspice` processes while verifying a circuit file, and the user pointed out afterward that they might have had their own LTSpice session open, which could have destroyed unsaved work. The danger is concrete, not theoretical — in a later Visio session the user genuinely did have a drawing open in their own Visio window while Claude's automation was running, so a bulk name-based kill would have destroyed real work.

### Identify what you spawned, by PID

Know the exact process identity of what Claude started and only ever stop that. Two reliable ways:

- If Claude starts the process directly, capture its PID from the launcher (e.g. PowerShell's `Start-Process ... -PassThru`) and only ever stop that exact PID.
- If the process is started indirectly — as with a COM automation object, where `New-Object -ComObject App.Application` causes the app to spawn out-of-process — snapshot the running PIDs for that image name *before* creating the object, snapshot again after, and treat the difference as "ours." This is provably safe because the user's pre-existing session is in the "before" set and therefore can never be selected.

Do not trust an application's own COM `ProcessID`-style property to be an OS process id without checking it: Visio 2016's `Application.ProcessID` was found to return an internal instance counter (values like 48591) that matched no real process, so cleanup code keyed on it silently targeted nothing while the real instance leaked.

### Verify the cleanup actually happened

Never assume a graceful shutdown call succeeded. `Quit()` and similar APIs can be a no-op: Visio 2016's `Application.Quit()` was measured to leave its process alive every time, even with no documents open and after fully releasing every COM reference, which caused one leaked `VISIO.EXE` per script invocation. The leak went unnoticed until the user asked why so many background processes were running and 15 orphaned instances had piled up.

So: after asking an application to exit, poll for the specific PIDs identified as Claude's until they actually disappear, and only if they outlive a short grace period force-stop those exact PIDs. Treat "did the thing I spawned actually go away" as part of the task, and prefer fixing the underlying cleanup bug over periodically sweeping up leftovers — when the user noticed the leaked Visio processes, what they asked for was the root cause fixed, not a one-time cleanup.

## Check for hangs sooner, not after a long timeout

The user wants Claude to notice a hung or stuck process sooner rather than letting a single long wait (e.g. a 30-45 second `-Wait`/timeout) run its full course before checking. This came up when batch-running LTSpice on a `.asc` schematic file launched LTSpice's full GUI shell instead of exiting headlessly, and the stuck process sat unnoticed until the user asked why it was taking so long.

Going forward, when running any command that could plausibly hang — particularly one that might launch a GUI application, wait on an external resource, or hasn't historically returned quickly — use shorter timeouts or check the process/output state more frequently instead of committing to one long wait, so a hang gets caught and killed promptly (by exact PID, per above) rather than discovered only when the user notices the delay.
