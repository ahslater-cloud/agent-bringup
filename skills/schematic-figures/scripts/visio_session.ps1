<#
Shared Visio COM session management for this skill. Dot-source it:

    . "$(Split-Path -Parent $MyInvocation.MyCommand.Path)\visio_session.ps1"

WHY THIS FILE EXISTS
--------------------
Two measured facts about Visio 2016 on this machine make naive COM cleanup leak a
VISIO.EXE process on every single run:

 1. `Application.Quit()` does NOT terminate the process. Verified with no documents
    open, after marking documents Saved and releasing every RCW in reverse order plus
    forcing a GC: the process was still alive afterwards in all cases. It is a no-op
    for teardown purposes here, so it can never be the only thing you rely on.

 2. `Application.ProcessID` is NOT an OS process id. It returned an internal instance
    counter (values like 48591, incrementing a few per launch) while the real spawned
    processes were 31908 / 20608 / 27140. Cleanup keyed on it targets nothing at all,
    which is exactly the bug that silently leaked 15 orphaned Visio instances.

So ownership is established by diffing the VISIO process list around the moment we
create the Application object, and teardown is *verified* rather than assumed.

SAFETY
------
The user runs Visio interactively for their own work and may well have a document open
with unsaved changes (this has actually been the case during a run). Never kill Visio by
image name. The before/after PID diff below is what makes force-stopping safe: any
pre-existing session is captured in the "before" snapshot and is therefore structurally
excluded from the set this code will ever touch.
#>

# NOTE: deliberately does NOT call Set-StrictMode. This file is dot-sourced, so any
# strict-mode setting here would apply to the *calling* script's scope too, where it
# breaks the normal "read an optional property off a ConvertFrom-Json object" pattern
# (e.g. $component.flipX on a spec that omits flipX throws instead of returning $null).

function Get-VisioPids {
    return @(Get-Process VISIO -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Id)
}

function Release-ComObject {
    param([Parameter(ValueFromPipeline = $true)]$Object)
    process {
        if ($null -eq $Object) { return }
        try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($Object) } catch { }
    }
}

<#
Creates an invisible Visio instance and returns a session object:
    .App              the Visio.Application COM object
    .OwnedPids        PIDs that appeared as a result of our launch - the ONLY PIDs
                      Close-VisioSession will ever stop
    .PreExistingPids  the user's own Visio processes, recorded so they can be shown to
                      be excluded (useful when reporting what was/wasn't touched)
#>
function New-VisioSession {
    param([switch]$Visible)

    $before = Get-VisioPids

    $app = New-Object -ComObject Visio.Application
    $app.Visible = [bool]$Visible
    # Answer any modal dialog with its default/cancel instead of blocking forever on an
    # invisible prompt (e.g. a "save changes?" box we would never see).
    $app.AlertResponse = 2

    # The spawned process may take a moment to show up in the process list.
    $owned = @()
    for ($i = 0; $i -lt 50; $i++) {
        $owned = @(Get-VisioPids | Where-Object { $_ -notin $before })
        if ($owned.Count -gt 0) { break }
        Start-Sleep -Milliseconds 100
    }

    return [PSCustomObject]@{
        App             = $app
        OwnedPids       = $owned
        PreExistingPids = $before
    }
}

<#
Tears down a session created by New-VisioSession, and confirms the processes we spawned
are actually gone.

  -Documents  Visio Document COM objects to close first. Each is marked Saved before
              closing so Visio cannot decide it needs a save prompt; pass documents you
              have already SaveAs'd or that are scratch/read-only. Order does not
              matter.
  -Extra      Any other COM objects (pages, shapes, masters, cells) to release before
              quitting. Releasing these is good hygiene - it is not sufficient on its
              own to make Visio exit (see the header), but leaving RCWs outstanding can
              keep other things pinned.

Returns a small report object describing what it stopped, so callers can surface it.
#>
function Close-VisioSession {
    param(
        [Parameter(Mandatory = $true)]$Session,
        [object[]]$Documents = @(),
        [object[]]$Extra = @(),
        [int]$GraceMilliseconds = 3000
    )

    foreach ($o in $Extra) { Release-ComObject $o }

    foreach ($d in $Documents) {
        if ($null -eq $d) { continue }
        try { $d.Saved = $true } catch { }
        try { $d.Close() } catch { }
        Release-ComObject $d
    }

    [GC]::Collect(); [GC]::WaitForPendingFinalizers()

    # Best-effort graceful exit. Measured to be a no-op on this Visio build, but it is
    # the correct thing to ask for first and costs nothing if a future version honours it.
    if ($null -ne $Session.App) {
        try { $Session.App.Quit() } catch { }
        Release-ComObject $Session.App
    }
    [GC]::Collect(); [GC]::WaitForPendingFinalizers()

    # Verify. Only ever consider the PIDs we established as ours.
    $deadline = [DateTime]::UtcNow.AddMilliseconds($GraceMilliseconds)
    $remaining = @($Session.OwnedPids)
    while ($remaining.Count -gt 0 -and [DateTime]::UtcNow -lt $deadline) {
        $remaining = @($remaining | Where-Object { Get-Process -Id $_ -ErrorAction SilentlyContinue })
        if ($remaining.Count -eq 0) { break }
        Start-Sleep -Milliseconds 200
    }

    $forced = @()
    foreach ($p in $remaining) {
        # Paranoia: never touch anything that existed before we started, even though the
        # diff already excludes it.
        if ($Session.PreExistingPids -contains $p) { continue }
        try {
            $proc = Get-Process -Id $p -ErrorAction Stop
            Stop-Process -Id $p -Force -ErrorAction Stop
            # Stop-Process returns before the process has finished exiting, so wait for
            # it here - otherwise the StillAlive check below reports a false failure.
            try { $proc.WaitForExit(5000) | Out-Null } catch { }
            $forced += $p
        } catch { }
    }

    $stillAlive = @($Session.OwnedPids | Where-Object { Get-Process -Id $_ -ErrorAction SilentlyContinue })

    return [PSCustomObject]@{
        OwnedPids     = @($Session.OwnedPids)
        ForceStopped  = $forced
        StillAlive    = $stillAlive
        UntouchedPids = @($Session.PreExistingPids)
    }
}
