<#
.SYNOPSIS
  One-time (re-runnable) preprocessing step: opens the user's Visio stencil via COM,
  drops every master onto a scratch page, and resolves every exposed connection point
  (pin) to coordinates local to that master's own bounding box.

  This avoids needing to hand-parse the stencil's raw OOXML (which is dominated by
  large base64 icon blobs) every time a circuit needs to be generated. Run this again
  whenever the source .vssx stencil changes (new/edited masters).

.OUTPUTS
  Writes references/component_catalog.json (array of master entries) next to this
  script's parent skill folder.
#>
param(
    [string]$StencilPath,
    [string]$OutJson
)

$ErrorActionPreference = "Stop"
$visSectionConnectionPts = 7

# Resolve script-relative paths in the body rather than in param defaults, where
# $PSScriptRoot is not reliably populated under `powershell -File`.
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
. "$scriptDir\visio_session.ps1"
if (-not $StencilPath) { $StencilPath = (Resolve-Path "$scriptDir\..\assets\BaseStencil.vssx").Path }
if (-not $OutJson) { $OutJson = Join-Path $scriptDir "..\references\component_catalog.json" }

function Get-ConnectionRows($shape) {
    $rows = @()
    $rc = 0
    try { $rc = $shape.RowCount($visSectionConnectionPts) } catch { $rc = 0 }
    for ($r = 0; $r -lt $rc; $r++) {
        $rows += [PSCustomObject]@{
            row  = $r
            x    = $shape.CellsSRC($visSectionConnectionPts, $r, 0).ResultIU
            y    = $shape.CellsSRC($visSectionConnectionPts, $r, 1).ResultIU
            dirx = $shape.CellsSRC($visSectionConnectionPts, $r, 2).Result("")
            diry = $shape.CellsSRC($visSectionConnectionPts, $r, 3).Result("")
        }
    }
    return $rows
}

# Recursively collect (Begin,End) points of every leaf (non-group) shape under $shape,
# in the immediate parent's local coordinate frame (valid because this stencil's group
# masters are flat: one level of leaf line-shapes directly under the top group, verified
# empirically - deeper nesting would need real transform composition, not just this).
#
# Each point also carries a "path" (1-based Shapes.Item indices from the master's top
# shape down to the leaf) rather than the leaf's raw COM shape ID - IDs are page-unique
# and reassigned per document/drop, but the traversal path into a given master's fixed
# internal shape tree is stable across drops, so it's what the generator script must use
# to re-locate "the same" lead sub-shape (e.g. shape.Shapes.Item(4)) for gluing later.
function Get-LeafEndpoints($s, [int[]]$path, [ref]$pointsList) {
    $n = $s.Shapes.Count
    if ($n -eq 0) {
        try {
            $bx = $s.Cells("BeginX").ResultIU; $by = $s.Cells("BeginY").ResultIU
            $ex = $s.Cells("EndX").ResultIU;   $ey = $s.Cells("EndY").ResultIU
            $pointsList.Value.Add([PSCustomObject]@{ x = $bx; y = $by; path = $path }) | Out-Null
            $pointsList.Value.Add([PSCustomObject]@{ x = $ex; y = $ey; path = $path }) | Out-Null
        } catch { }
        return
    }
    for ($i = 1; $i -le $n; $i++) {
        Get-LeafEndpoints ($s.Shapes.Item($i)) ($path + $i) $pointsList
    }
}

$session = $null
$stencil = $null
$doc = $null
try {
    $session = New-VisioSession
    $visio = $session.App

    $visOpenRO = 2
    $visOpenDocked = 4
    $stencil = $visio.Documents.OpenEx($StencilPath, ($visOpenRO -bor $visOpenDocked))
    $doc = $visio.Documents.Add("")
    $page = $doc.Pages.Item(1)

    $catalog = New-Object System.Collections.ArrayList
    $gx = 1.0
    $gy = 1.0
    $masterCount = $stencil.Masters.Count
    $edgeTol = 0.001

    for ($mi = 1; $mi -le $masterCount; $mi++) {
        $master = $stencil.Masters.Item($mi)
        $name = $master.NameU

        try {
            $shape = $page.Drop($master, $gx, $gy)
        } catch {
            $catalog.Add([ordered]@{ name = $name; error = "drop_failed: $($_.Exception.Message)" }) | Out-Null
            continue
        }
        $gx += 1.0
        if ($gx -gt 10) { $gx = 1.0; $gy += 1.0 }

        $width = $shape.Cells("Width").ResultIU
        $height = $shape.Cells("Height").ResultIU
        $subCount = $shape.Shapes.Count
        $pins = New-Object System.Collections.ArrayList
        $method = ""

        if ($subCount -eq 0) {
            # Simple, non-grouped master (e.g. 'res'): its own formal Connection Points
            # section is the only source of pin data - there's no lead geometry to fall
            # back on. Pins may sit slightly outside the drawn geometry on purpose (visual
            # clearance for wire attachment), so no edge/bbox filtering is applied here.
            $method = "top_level_connection_pts"
            foreach ($p in (Get-ConnectionRows $shape)) {
                $pins.Add([ordered]@{ subshape_id = $null; x = $p.x; y = $p.y; dirx = $p.dirx; diry = $p.diry }) | Out-Null
            }
        } else {
            # Grouped master (e.g. transistors, gates): this stencil does not
            # reliably mark every true external lead with a formal Connection Points row
            # (some formal rows are actually internal glue joints; some real leads have
            # no formal row at all). Real external leads are, geometrically, the endpoints
            # that (a) touch the master's own bounding-box edge and (b) are NOT shared
            # with any other lead's endpoint (shared points are internal joints holding
            # the symbol's sub-shapes together). Verified against NMOS: this correctly
            # yields exactly its 3 true terminals (gate/drain/source).
            $method = "geometric_edge_endpoints"
            $allPoints = New-Object System.Collections.ArrayList
            Get-LeafEndpoints $shape @() ([ref]$allPoints)

            $groups = $allPoints | Group-Object { "{0:F4}|{1:F4}" -f $_.x, $_.y }
            foreach ($g in $groups) {
                if ($g.Count -ne 1) { continue }  # shared point -> internal joint, skip
                $pt = $g.Group[0]
                $onEdge = ([Math]::Abs($pt.x) -lt $edgeTol) -or ([Math]::Abs($pt.x - $width) -lt $edgeTol) -or `
                          ([Math]::Abs($pt.y) -lt $edgeTol) -or ([Math]::Abs($pt.y - $height) -lt $edgeTol)
                if (-not $onEdge) { continue }
                $pins.Add([ordered]@{ subshape_path = @($pt.path); x = $pt.x; y = $pt.y; dirx = $null; diry = $null }) | Out-Null
            }
        }

        $catalog.Add([ordered]@{
            name = $name
            width = $width
            height = $height
            is_group = ($subCount -gt 0)
            pin_method = $method
            pin_count = $pins.Count
            pins = $pins
        }) | Out-Null
    }

    $json = $catalog | ConvertTo-Json -Depth 8
    $outDir = Split-Path $OutJson -Parent
    if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($OutJson, $json, $utf8NoBom)
    Write-Output "Wrote catalog with $($catalog.Count) masters to $OutJson"
}
finally {
    if ($session) {
        $docs = @($doc, $stencil) | Where-Object { $_ }
        $report = Close-VisioSession -Session $session -Documents $docs
        if ($report.StillAlive.Count -gt 0) {
            Write-Warning "Visio PID(s) $($report.StillAlive -join ',') could not be stopped - investigate before running again."
        }
        Write-Output "cleanup: spawned=[$($report.OwnedPids -join ',')] force-stopped=[$($report.ForceStopped -join ',')] left-alone=[$($report.UntouchedPids -join ',')]"
    }
}
