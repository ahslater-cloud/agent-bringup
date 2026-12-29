<#
.SYNOPSIS
  Builds a real Visio .vsdx schematic from a circuit spec JSON, using masters from the
  bundled ClaudeStencil.vssx stencil, with orthogonal (Manhattan) wire routing.

.DESCRIPTION
  Drives Visio via COM so Visio itself computes shape geometry and glue, then:
    - resolves every pin to a true absolute page coordinate via an explicit
      local->page transform (needed so routes can be built on-axis from the pin),
    - routes each wire as horizontal/vertical segments only, detouring around other
      symbols' keep-out boxes,
    - re-reads the drawn geometry back out of Visio and FAILS the build if any segment
      is diagonal or any segment is unreasonably long relative to the symbols,
    - exports a PDF so the result can actually be looked at before delivery, plus an SVG.

.PARAMETER SpecPath
  Circuit spec JSON. See references/circuit_spec_schema.md.

.NOTES
  Teardown goes through Close-VisioSession (visio_session.ps1), which force-stops only
  the PIDs this script's own Visio instance created. Never kill Visio by name.
#>
param(
    [Parameter(Mandatory = $true)][string]$SpecPath,
    [string]$StencilPath,
    [string]$OverridesPath,
    [string]$CatalogPath,
    [double]$Clearance = 0.07,
    [double]$Stub = 0.08,
    [switch]$SkipPdf,
    [switch]$SkipSvg
)

$ErrorActionPreference = "Stop"
$visSectionConnectionPts = 7
$EPS = 0.0015

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
. "$scriptDir\visio_session.ps1"
if (-not $StencilPath)   { $StencilPath   = (Resolve-Path "$scriptDir\..\assets\ClaudeStencil.vssx").Path }
if (-not $OverridesPath) { $OverridesPath = Join-Path $scriptDir "..\references\pin_overrides.json" }
if (-not $CatalogPath)   { $CatalogPath   = Join-Path $scriptDir "..\references\component_catalog.json" }

function Load-JsonFile($path) {
    return (Get-Content -Path $path -Raw -Encoding UTF8) | ConvertFrom-Json
}

# Reads an optional property off a ConvertFrom-Json object. Goes through
# PSObject.Properties so it still works if strict mode is ever in effect.
function Get-SpecProp($obj, [string]$name, $default = $null) {
    if ($null -eq $obj) { return $default }
    $p = $obj.PSObject.Properties[$name]
    if ($null -eq $p -or $null -eq $p.Value) { return $default }
    return $p.Value
}

# ---------------------------------------------------------------- geometry helpers

# Transforms a point from a dropped shape's local frame (origin at lower-left of the
# unrotated shape, inches) into absolute page coordinates, honouring angle and flips.
# Wire routing lives or dies on this being right: if a pin's absolute position is even
# slightly wrong, the first segment leaves the pin off-axis and reads as a diagonal.
function ConvertTo-PageXY($placement, [double]$lx, [double]$ly) {
    $u = $lx - $placement.LocPinX
    $v = $ly - $placement.LocPinY
    if ($placement.FlipX) { $u = -$u }
    if ($placement.FlipY) { $v = -$v }
    $c = [Math]::Cos($placement.AngleRad)
    $s = [Math]::Sin($placement.AngleRad)
    return @(
        ($placement.PinX + ($u * $c - $v * $s)),
        ($placement.PinY + ($u * $s + $v * $c))
    )
}

function Get-PlacementBBox($placement) {
    $xs = @(); $ys = @()
    foreach ($corner in @(@(0,0), @($placement.Width,0), @($placement.Width,$placement.Height), @(0,$placement.Height))) {
        $p = ConvertTo-PageXY $placement $corner[0] $corner[1]
        $xs += $p[0]; $ys += $p[1]
    }
    return [PSCustomObject]@{
        Left   = ($xs | Measure-Object -Minimum).Minimum
        Right  = ($xs | Measure-Object -Maximum).Maximum
        Bottom = ($ys | Measure-Object -Minimum).Minimum
        Top    = ($ys | Measure-Object -Maximum).Maximum
    }
}

# Rotates a pin's outward direction by the placement's angle/flips so a rotated part's
# pins still stub out away from the body.
function Get-RotatedDir($placement, [string]$dir) {
    $vec = switch ($dir) {
        "left"  { @(-1.0, 0.0) }
        "right" { @( 1.0, 0.0) }
        "up"    { @( 0.0, 1.0) }
        "down"  { @( 0.0,-1.0) }
        default { throw "Unknown pin direction '$dir'" }
    }
    $u = $vec[0]; $v = $vec[1]
    if ($placement.FlipX) { $u = -$u }
    if ($placement.FlipY) { $v = -$v }
    $c = [Math]::Cos($placement.AngleRad); $s = [Math]::Sin($placement.AngleRad)
    $rx = $u * $c - $v * $s
    $ry = $u * $s + $v * $c
    # Snap back to the nearest axis so stubs stay exactly on-axis.
    if ([Math]::Abs($rx) -ge [Math]::Abs($ry)) {
        if ($rx -ge 0) { return @(1.0, 0.0) } else { return @(-1.0, 0.0) }
    } else {
        if ($ry -ge 0) { return @(0.0, 1.0) } else { return @(0.0, -1.0) }
    }
}

# Axis-aligned segment vs axis-aligned rectangle overlap.
function Test-SegmentHitsBox($x1, $y1, $x2, $y2, $box) {
    $sLeft   = [Math]::Min($x1, $x2); $sRight = [Math]::Max($x1, $x2)
    $sBottom = [Math]::Min($y1, $y2); $sTop   = [Math]::Max($y1, $y2)
    if ($sRight -le $box.Left + $EPS)   { return $false }
    if ($sLeft  -ge $box.Right - $EPS)  { return $false }
    if ($sTop   -le $box.Bottom + $EPS) { return $false }
    if ($sBottom -ge $box.Top - $EPS)   { return $false }
    return $true
}

# Checks segments [fromSeg, toSeg) of a polyline against a set of boxes.
function Test-PathClearRange($points, $boxes, [int]$fromSeg, [int]$toSeg) {
    for ($i = $fromSeg; $i -lt $toSeg; $i++) {
        if ($i -lt 0 -or $i -ge $points.Count - 1) { continue }
        foreach ($b in $boxes) {
            if (Test-SegmentHitsBox $points[$i][0] $points[$i][1] $points[$i+1][0] $points[$i+1][1] $b) {
                return $false
            }
        }
    }
    return $true
}

function Get-ManhattanDist($p, $q) {
    return ([Math]::Abs($p[0] - $q[0]) + [Math]::Abs($p[1] - $q[1]))
}

<#
Checks the path against the endpoint components' own bodies.

A pin's short lead-in has to penetrate its own symbol's bounding box to reach the pin, so
that much must be exempt - but exempting the whole first/last SEGMENT would be far too
permissive: a long first segment could then run clean through the symbol it starts on,
which is exactly the "wire straight through the part" defect this router exists to
prevent. So only the stub-length lead at each end is exempt, and everything beyond it -
including the remainder of the first and last segments - is checked.
#>
function Test-BodiesClear($points, $a1, $b1, $posA, $posB, [double]$stub, $boxes) {
    $n = $points.Count
    if ($n -lt 2) { return $true }
    $checks = @()

    if ($n -eq 2) {
        # A straight shot from pin to pin is ONE segment that is simultaneously the first
        # and the last, so both stub leads have to come off it - checking it from posA or
        # up to posB would re-include the very lead-in that is meant to be exempt. Getting
        # this wrong rejects a perfectly good straight wire whenever a pin sits inside its
        # own symbol's bounding box (as a terminal marker's does), and the router then
        # falls back to a pointless detour around the part.
        if (Get-ManhattanDist $a1 $b1 -gt $EPS) { $checks += ,@($a1, $b1) }
    } else {
        # First segment, trimmed to start at the stub end.
        if (Get-ManhattanDist $posA $points[1] -gt $stub + $EPS) {
            $checks += ,@($a1, $points[1])
        }
        # Last segment, trimmed to stop at the stub end.
        if (Get-ManhattanDist $posB $points[$n-2] -gt $stub + $EPS) {
            $checks += ,@($points[$n-2], $b1)
        }
        # Everything in between, in full.
        for ($i = 1; $i -le $n - 3; $i++) {
            $checks += ,@($points[$i], $points[$i+1])
        }
    }

    foreach ($c in $checks) {
        foreach ($b in $boxes) {
            if (Test-SegmentHitsBox $c[0][0] $c[0][1] $c[1][0] $c[1][1] $b) { return $false }
        }
    }
    return $true
}

function Get-PathStats($points) {
    $total = 0.0; $maxSeg = 0.0
    for ($i = 0; $i -lt $points.Count - 1; $i++) {
        $len = [Math]::Abs($points[$i+1][0] - $points[$i][0]) + [Math]::Abs($points[$i+1][1] - $points[$i][1])
        $total += $len
        if ($len -gt $maxSeg) { $maxSeg = $len }
    }
    return [PSCustomObject]@{ Total = $total; MaxSeg = $maxSeg; Bends = ($points.Count - 2) }
}

# Collapses collinear/zero-length runs so we don't emit degenerate segments.
function Compress-Path($points) {
    $out = @()
    foreach ($p in $points) {
        if ($out.Count -eq 0) { $out += ,$p; continue }
        $last = $out[$out.Count - 1]
        if ([Math]::Abs($p[0] - $last[0]) -lt $EPS -and [Math]::Abs($p[1] - $last[1]) -lt $EPS) { continue }
        $out += ,$p
    }
    # remove middle points that don't turn
    $changed = $true
    while ($changed -and $out.Count -ge 3) {
        $changed = $false
        for ($i = 1; $i -lt $out.Count - 1; $i++) {
            $a = $out[$i-1]; $b = $out[$i]; $c = $out[$i+1]
            $collinearX = ([Math]::Abs($a[0]-$b[0]) -lt $EPS) -and ([Math]::Abs($b[0]-$c[0]) -lt $EPS)
            $collinearY = ([Math]::Abs($a[1]-$b[1]) -lt $EPS) -and ([Math]::Abs($b[1]-$c[1]) -lt $EPS)
            if ($collinearX -or $collinearY) {
                $new = @()
                for ($j = 0; $j -lt $out.Count; $j++) { if ($j -ne $i) { $new += ,$out[$j] } }
                $out = $new; $changed = $true; break
            }
        }
    }
    return $out
}

<#
Routes pin A to pin B using horizontal/vertical segments only.

Both pins first stub outward along their own direction (so a wire never emerges sideways
through its symbol's body), then the stub ends are joined by whichever candidate path is
clear and has the fewest bends / shortest length. Detour candidates that go over, under,
or around the involved symbols are what make a same-part feedback wire (output on the
right back to an input on the left) route around the triangle instead of straight through
it.

Clearance is deliberately two-tier, because a single rule can't express what a schematic
actually needs:
  - othersInflated: other components' boxes plus a clearance margin. The WHOLE path must
    stay out of these - keep real breathing room from symbols this wire has no business
    near.
  - endpointsRaw: the un-inflated bodies of the two components this wire terminates on.
    Only the interior segments must avoid these, because the lead-in to a pin has to
    approach its own symbol. This is what lets a feedback wire run close alongside its
    own op-amp while still refusing to cut through the triangle.
#>
function Get-OrthogonalRoute($posA, $dirA, $posB, $dirB, $othersInflated, $endpointsRaw, $envelope, [double]$stub, [double]$clearance) {
    $a1 = @(($posA[0] + $dirA[0] * $stub), ($posA[1] + $dirA[1] * $stub))
    $b1 = @(($posB[0] + $dirB[0] * $stub), ($posB[1] + $dirB[1] * $stub))

    $candidates = @()
    # Direct, if the stub ends already line up on one axis.
    if ([Math]::Abs($a1[0] - $b1[0]) -lt $EPS -or [Math]::Abs($a1[1] - $b1[1]) -lt $EPS) {
        $candidates += ,@($a1, $b1)
    }
    # Single-corner doglegs.
    $candidates += ,@($a1, @($b1[0], $a1[1]), $b1)
    $candidates += ,@($a1, @($a1[0], $b1[1]), $b1)
    # Two-corner jogs through a midline.
    $mx = ($a1[0] + $b1[0]) / 2.0
    $my = ($a1[1] + $b1[1]) / 2.0
    $candidates += ,@($a1, @($mx, $a1[1]), @($mx, $b1[1]), $b1)
    $candidates += ,@($a1, @($a1[0], $my), @($b1[0], $my), $b1)
    # Detours fully above / below / left / right of everything involved.
    $yAbove = $envelope.Top + $clearance
    $yBelow = $envelope.Bottom - $clearance
    $xLeft  = $envelope.Left - $clearance
    $xRight = $envelope.Right + $clearance
    $candidates += ,@($a1, @($a1[0], $yAbove), @($b1[0], $yAbove), $b1)
    $candidates += ,@($a1, @($a1[0], $yBelow), @($b1[0], $yBelow), $b1)
    $candidates += ,@($a1, @($xLeft, $a1[1]), @($xLeft, $b1[1]), $b1)
    $candidates += ,@($a1, @($xRight, $a1[1]), @($xRight, $b1[1]), $b1)

    $best = $null; $bestScore = $null
    foreach ($mid in $candidates) {
        $full = @(,$posA) + $mid + @(,$posB)
        $full = Compress-Path $full
        # Verify axis-alignment of every segment; reject anything diagonal outright.
        $ok = $true
        for ($i = 0; $i -lt $full.Count - 1; $i++) {
            $dx = [Math]::Abs($full[$i+1][0] - $full[$i][0])
            $dy = [Math]::Abs($full[$i+1][1] - $full[$i][1])
            if ($dx -gt $EPS -and $dy -gt $EPS) { $ok = $false; break }
        }
        if (-not $ok) { continue }

        # Whole path must respect other components' inflated keep-outs...
        if (-not (Test-PathClearRange $full $othersInflated 0 ($full.Count - 1))) { continue }
        # ...while the endpoints' own bodies are checked everywhere except the short
        # stub lead that necessarily reaches into them.
        if (-not (Test-BodiesClear $full $a1 $b1 $posA $posB $stub $endpointsRaw)) { continue }

        $stats = Get-PathStats $full
        $score = @($stats.Bends, [Math]::Round($stats.Total, 4), [Math]::Round($stats.MaxSeg, 4))
        if ($null -eq $bestScore) { $best = $full; $bestScore = $score; continue }
        for ($k = 0; $k -lt 3; $k++) {
            if ($score[$k] -lt $bestScore[$k]) { $best = $full; $bestScore = $score; break }
            if ($score[$k] -gt $bestScore[$k]) { break }
        }
    }

    if ($null -eq $best) {
        # Last resort that is still never diagonal: out, around the top, and back in.
        $y = $envelope.Top + $clearance * 2
        $best = Compress-Path @(,$posA) + @(@($a1[0], $a1[1]), @($a1[0], $y), @($b1[0], $y), @($b1[0], $b1[1])) + @(,$posB)
    }
    return $best
}

# ---------------------------------------------------------------- stroke helpers

<#
Collects the LineWeight of every *leaf* stroked sub-shape under a placed symbol.

Leaf-only matters: a group's own LineWeight cell is inherited boilerplate that says
nothing about what is actually drawn, so counting it would bias the result. Shapes with
LinePattern 0 draw no line at all and are skipped for the same reason.
#>
function Add-LeafLineWeights($shape, $acc) {
    $kids = 0
    try { $kids = $shape.Shapes.Count } catch { $kids = 0 }
    if ($kids -gt 0) {
        for ($i = 1; $i -le $kids; $i++) {
            Add-LeafLineWeights $shape.Shapes.Item($i) $acc
        }
        return
    }
    try {
        if ($shape.Cells("LinePattern").ResultIU -eq 0) { return }
        [void]$acc.Add([Math]::Round($shape.Cells("LineWeight").ResultIU, 5))
    } catch { }
}

# True if this line shape is glued at the named end ("Begin" or "End").
function Test-EndGlued($seg, [string]$end) {
    try {
        foreach ($c in $seg.Connects) {
            if ($c.FromCell.Name -like "$end*") { return $true }
        }
    } catch { }
    return $false
}

function Get-PointDistance($ax, $ay, $bx, $by) {
    return [Math]::Sqrt((($bx - $ax) * ($bx - $ax)) + (($by - $ay) * ($by - $ay)))
}

# ---------------------------------------------------------------- main

$session = $null
$stencil = $null
$doc = $null
$verifyDoc = $null
$problems = @()
try {
    $spec = Load-JsonFile $SpecPath
    $overrides = (Load-JsonFile $OverridesPath).masters
    $catalog = Load-JsonFile $CatalogPath

    $session = New-VisioSession
    $visio = $session.App
    $stencil = $visio.Documents.OpenEx($StencilPath, (2 -bor 4))   # read-only, docked
    $doc = $visio.Documents.Add("")
    $page = $doc.Pages.Item(1)

    # ---- place components
    $placements = @{}
    foreach ($comp in $spec.components) {
        try { $master = $stencil.Masters.ItemU($comp.master) }
        catch { throw "Master '$($comp.master)' not found in stencil (component '$($comp.id)')" }

        $shape = $page.Drop($master, [double]$comp.x, [double]$comp.y)

        # `angle` is an ABSOLUTE page rotation and is always applied, including the 0
        # default. That matters because some masters carry an intrinsic rotation of their
        # own - `res` is stored as a 0.25x0.125 shape at Angle=-90, i.e. drawn vertical -
        # so "just leave it alone" would silently give a different orientation per master.
        # Forcing the angle normalises every master to a predictable frame.
        $angleDeg = [double](Get-SpecProp $comp "angle" 0)
        $shape.Cells("Angle").ResultIU = $angleDeg * [Math]::PI / 180.0
        if ([bool](Get-SpecProp $comp "flipX" $false)) { $shape.Cells("FlipX").ResultIU = 1 }
        if ([bool](Get-SpecProp $comp "flipY" $false)) { $shape.Cells("FlipY").ResultIU = 1 }
        $label = Get-SpecProp $comp "label"
        if ($label) { $shape.Text = $label }
        # `scale` enlarges a master uniformly (e.g. a TIA drawn bigger than a buffer).
        # Pin coordinates in pin_overrides.json scale with it in Get-PinInfo.
        $scale = [double](Get-SpecProp $comp "scale" 1.0)
        if ($scale -ne 1.0) {
            $shape.Cells("Width").ResultIU = $shape.Cells("Width").ResultIU * $scale
            $shape.Cells("Height").ResultIU = $shape.Cells("Height").ResultIU * $scale
        }
        # `w`/`h` resize a box-like master (Block) non-uniformly; such a component then
        # carries its own `pins` list (local coords in the resized frame), since the
        # master's fixed mid-side pins no longer describe it.
        $cw = Get-SpecProp $comp "w"; $chh = Get-SpecProp $comp "h"
        if ($cw)  { $shape.Cells("Width").ResultIU = [double]$cw }
        if ($chh) { $shape.Cells("Height").ResultIU = [double]$chh }

        # Read the transform back out of Visio rather than trusting what we asked for.
        # Pin coordinates are computed from these, and a wrong transform puts every pin -
        # and therefore every wire endpoint - in the wrong place.
        $pl = [PSCustomObject]@{
            Id       = $comp.id
            Master   = $comp.master
            Shape    = $shape
            Scale    = $scale
            PinX     = $shape.Cells("PinX").ResultIU
            PinY     = $shape.Cells("PinY").ResultIU
            LocPinX  = $shape.Cells("LocPinX").ResultIU
            LocPinY  = $shape.Cells("LocPinY").ResultIU
            Width    = $shape.Cells("Width").ResultIU
            Height   = $shape.Cells("Height").ResultIU
            AngleRad = $shape.Cells("Angle").ResultIU
            FlipX    = ($shape.Cells("FlipX").ResultIU -ne 0)
            FlipY    = ($shape.Cells("FlipY").ResultIU -ne 0)
            CustomPins = (Get-SpecProp $comp "pins")
        }
        $pl | Add-Member -NotePropertyName BBox -NotePropertyValue (Get-PlacementBBox $pl)
        $placements[$comp.id] = $pl
    }

    $maxSymbolDim = 0.0
    foreach ($pl in $placements.Values) {
        $d = [Math]::Max($pl.BBox.Right - $pl.BBox.Left, $pl.BBox.Top - $pl.BBox.Bottom)
        if ($d -gt $maxSymbolDim) { $maxSymbolDim = $d }
    }

    # ---- stroke weight. Wires are drawn with DrawLine, which takes the page's default
    # line style, not the stencil's - so left alone they come out a different thickness
    # from the symbols they connect and the schematic reads as two overlaid drawings.
    # Sample what the placed symbols actually use and match it.
    $lwSamples = New-Object System.Collections.ArrayList
    foreach ($pl in $placements.Values) { Add-LeafLineWeights $pl.Shape $lwSamples }
    $lwGroups = @($lwSamples | Group-Object | Sort-Object Count -Descending)
    if ($lwGroups.Count -eq 0) {
        $componentLineWeight = 0.01
        $problems += "LINE WEIGHT: could not read a stroke weight off any placed symbol; defaulting wires to 0.01in"
    } else {
        $componentLineWeight = [double]$lwGroups[0].Name
    }
    # The stencil is hand-built and not internally consistent, so say so rather than
    # silently picking the most common value and pretending it was unanimous.
    $lwDistinct = @($lwGroups | ForEach-Object { [double]$_.Name })
    if ($lwDistinct.Count -gt 1) {
        $spread = ($lwGroups | ForEach-Object { "$([Math]::Round([double]$_.Name,4))in x$($_.Count)" }) -join ', '
        Write-Output "note:     symbols use mixed stroke weights ($spread); wires scaled from the most common"
    }
    # Two-level hierarchy (Galal & Razavi JSSC style): thin wires, heavy symbol bodies.
    $wireRatio = [double](Get-SpecProp $spec "wireWeightRatio" 0.667)
    $wireLineWeight = $componentLineWeight * $wireRatio

    # ---- junctions: bare points where three or more wires meet. A pin may carry only one
    # wire (two wires converging on a pin is ambiguous and reads badly), so any fan-out -
    # e.g. a buffer output feeding both its own feedback and the next stage - must branch
    # at a junction instead.
    $junctions = @{}
    foreach ($j in @(Get-SpecProp $spec "junctions" @())) {
        $junctions[$j.id] = [PSCustomObject]@{
            Id = $j.id; Pos = @([double]$j.x, [double]$j.y); Ends = 0
        }
    }

    # ---- pin resolution
    function Get-PinInfo($compId, $pinName) {
        if ($junctions.ContainsKey($compId)) {
            $j = $junctions[$compId]
            $j.Ends = $j.Ends + 1
            # No stub direction: a junction is a bare point, so the router starts routing
            # from it immediately.
            return [PSCustomObject]@{
                Placement = $null; LocalX = 0.0; LocalY = 0.0
                Pos = $j.Pos; Dir = @(0.0, 0.0)
            }
        }
        $pl = $placements[$compId]
        if (-not $pl) { throw "Wire references unknown component or junction id '$compId'" }
        $ov = Get-SpecProp $overrides $pl.Master
        if ($pl.CustomPins) { $ov = [PSCustomObject]@{ pins = $pl.CustomPins } }
        if ($null -eq $ov) {
            throw "Master '$($pl.Master)' has no verified pin data in pin_overrides.json - verify it first (see references/component_notes.md) rather than guessing at its pins."
        }
        $pin = $ov.pins | Where-Object { [string]$_.name -eq [string]$pinName } | Select-Object -First 1
        if ($null -eq $pin) {
            $names = ($ov.pins | ForEach-Object { $_.name }) -join ', '
            throw "Master '$($pl.Master)' has no pin named '$pinName' (available: $names)"
        }
        $lx = [double]$pin.x * $pl.Scale; $ly = [double]$pin.y * $pl.Scale
        $abs = ConvertTo-PageXY $pl $lx $ly
        return [PSCustomObject]@{
            Placement = $pl
            LocalX    = $lx
            LocalY    = $ly
            Pos       = $abs
            Dir       = Get-RotatedDir $pl ([string]$pin.dir)
        }
    }

    # ---- route + draw wires
    $drawn = @()
    foreach ($wire in $spec.wires) {
        $pa = Get-PinInfo $wire.from.component $wire.from.pin
        $pb = Get-PinInfo $wire.to.component   $wire.to.pin

        # See Get-OrthogonalRoute's header for why clearance is split in two.
        $endpointIds = @()
        foreach ($p in @($pa, $pb)) { if ($p.Placement) { $endpointIds += $p.Placement.Id } }

        $othersInflated = @()
        $endpointsRaw = @()
        foreach ($pl in $placements.Values) {
            if ($endpointIds -contains $pl.Id) {
                $endpointsRaw += [PSCustomObject]@{
                    Left = $pl.BBox.Left; Right = $pl.BBox.Right
                    Bottom = $pl.BBox.Bottom; Top = $pl.BBox.Top
                }
            } else {
                $othersInflated += [PSCustomObject]@{
                    Left   = $pl.BBox.Left - $Clearance
                    Right  = $pl.BBox.Right + $Clearance
                    Bottom = $pl.BBox.Bottom - $Clearance
                    Top    = $pl.BBox.Top + $Clearance
                }
            }
        }

        # Envelope drives the "go around everything involved" detour candidates. Junction
        # endpoints contribute just their point.
        $exs = @(); $eys = @()
        foreach ($p in @($pa, $pb)) {
            if ($p.Placement) {
                $exs += @($p.Placement.BBox.Left, $p.Placement.BBox.Right)
                $eys += @($p.Placement.BBox.Bottom, $p.Placement.BBox.Top)
            } else {
                $exs += $p.Pos[0]; $eys += $p.Pos[1]
            }
        }
        $envelope = [PSCustomObject]@{
            Left   = ($exs | Measure-Object -Minimum).Minimum
            Right  = ($exs | Measure-Object -Maximum).Maximum
            Bottom = ($eys | Measure-Object -Minimum).Minimum
            Top    = ($eys | Measure-Object -Maximum).Maximum
        }

        # "via": explicit corner points for a wire the router won't find on its own - a
        # global feedback return brought back along a bus row under the whole circuit.
        # Consecutive points must share x or y; the diagonal check catches a bad list.
        $via = Get-SpecProp $wire "via" $null
        if ($via) {
            # ConvertFrom-Json unrolls a one-point list [[x,y]] into [x,y]; re-wrap it.
            if ($via[0] -is [ValueType]) { $via = , @($via) }
            $route = @(, @([double]$pa.Pos[0], [double]$pa.Pos[1]))
            foreach ($v in $via) { $route += , @([double]$v[0], [double]$v[1]) }
            $route += , @([double]$pb.Pos[0], [double]$pb.Pos[1])
        } else {
            $route = Get-OrthogonalRoute $pa.Pos $pa.Dir $pb.Pos $pb.Dir $othersInflated $endpointsRaw $envelope $Stub $Clearance
        }

        $segShapes = @()
        for ($i = 0; $i -lt $route.Count - 1; $i++) {
            $s = $page.DrawLine($route[$i][0], $route[$i][1], $route[$i+1][0], $route[$i+1][1])
            $s.Cells("LineWeight").ResultIU = $wireLineWeight
            $s.Cells("LineColor").FormulaU = "RGB(0,0,0)"
            $s.Cells("LinePattern").FormulaU = "1"
            $s.Cells("BeginArrow").FormulaU = "0"
            $s.Cells("EndArrow").FormulaU = "0"
            $segShapes += $s
        }

        # Glue the two terminal ends to the actual pins so the wiring is real - dragging a
        # component in Visio keeps its wires attached. Junction ends have no shape to glue
        # to; they just terminate at the point.
        foreach ($endInfo in @(@{P=$pa; Idx=0; End='Begin'}, @{P=$pb; Idx=($segShapes.Count-1); End='End'})) {
            $pin = $endInfo.P
            if ($null -eq $pin.Placement) { continue }
            $target = $pin.Placement.Shape
            $row = $target.AddRow($visSectionConnectionPts, -1, 0)
            $target.CellsSRC($visSectionConnectionPts, $row, 0).ResultIU = $pin.LocalX
            $target.CellsSRC($visSectionConnectionPts, $row, 1).ResultIU = $pin.LocalY
            $cell = $target.CellsU("Connections.X$($row + 1)")
            $seg = $segShapes[$endInfo.Idx]
            $seg.CellsU("$($endInfo.End)X").GlueTo($cell)
        }

        # Gluing snaps an endpoint to the pin's exact position, which can nudge a segment
        # a hair off-axis. Re-square every segment against the glued reality so the
        # "no diagonals" rule holds in the saved file, not just in the plan.
        foreach ($seg in $segShapes) {
            $bx = $seg.Cells("BeginX").ResultIU; $by = $seg.Cells("BeginY").ResultIU
            $ex = $seg.Cells("EndX").ResultIU;   $ey = $seg.Cells("EndY").ResultIU
            $dx = [Math]::Abs($ex - $bx); $dy = [Math]::Abs($ey - $by)
            if ($dx -gt $EPS -and $dy -gt $EPS) {
                if ($dx -lt $dy) { $seg.Cells("EndX").ResultIU = $bx }
                else             { $seg.Cells("EndY").ResultIU = $by }
            }
        }

        $drawn += [PSCustomObject]@{
            Label = "$($wire.from.component).$($wire.from.pin) -> $($wire.to.component).$($wire.to.pin)"
            Return = [bool](Get-SpecProp $wire "return" $false)
            Shapes = $segShapes
            Route = $route
            # Where each end is required to terminate, and whether that end is a real pin
            # (so it must be glued) or a bare junction point (nothing to glue to).
            FromPos = $pa.Pos
            ToPos   = $pb.Pos
            FromIsPin = ($null -ne $pa.Placement)
            ToIsPin   = ($null -ne $pb.Placement)
            FromShape = $(if ($pa.Placement) { $pa.Placement.Shape } else { $null })
            ToShape   = $(if ($pb.Placement) { $pb.Placement.Shape } else { $null })
        }
    }

    # ---- junction dots. Only where 3+ wire ends meet: a dot on a 2-wire corner would
    # falsely imply a node, and no dot at a 3-way meeting reads as wires merely crossing.
    # Radius scales with the symbol stroke so the dot stays visible; in the JSSC style
    # a dot is roughly twice the heavy symbol stroke across (~4x the thin wire).
    $dotR = [Math]::Max(0.016, $componentLineWeight * 1.25)
    foreach ($j in $junctions.Values) {
        if ($j.Ends -lt 3) { continue }
        $dot = $page.DrawOval($j.Pos[0] - $dotR, $j.Pos[1] - $dotR, $j.Pos[0] + $dotR, $j.Pos[1] + $dotR)
        $dot.Cells("FillForegnd").FormulaU = "RGB(0,0,0)"
        $dot.Cells("FillPattern").FormulaU = "1"
        $dot.Cells("LinePattern").FormulaU = "0"
    }

    # ---- free-standing text annotations. These exist because the master symbols are
    # tiny (a resistor is 0.25in wide) and Visio centres a shape's own Text inside its
    # bounding box, wrapping it one character per line - so a component `label` of more
    # than a character or two renders as an unreadable vertical stack straight through
    # the symbol. Reference designators and values therefore go next to the part as
    # separate borderless text boxes, positioned by the caller.
    foreach ($ann in @(Get-SpecProp $spec "annotations" @())) {
        $aw = [double](Get-SpecProp $ann "width" 0.5)
        $ah = [double](Get-SpecProp $ann "height" 0.16)
        $ax = [double]$ann.x
        $ay = [double]$ann.y
        $box = $page.DrawRectangle($ax - $aw / 2, $ay - $ah / 2, $ax + $aw / 2, $ay + $ah / 2)
        $box.Cells("LinePattern").FormulaU = "0"
        $box.Cells("FillPattern").FormulaU = "0"
        # Zero the text-block margins. Visio defaults them to 4pt a side, which silently
        # eats ~0.11in of a box's width - enough that a two-character reference designator
        # in a 0.22in box wraps to one character per line. With these at zero the `width`
        # in the spec is the width the text actually gets.
        foreach ($mCell in @("LeftMargin", "RightMargin", "TopMargin", "BottomMargin")) {
            try { $box.Cells($mCell).FormulaU = "0 pt" } catch { }
        }
        # JSSC-style markup: everything bold; a token "X_sub" or "M1" renders as an italic
        # letter with an upright subscript, a lone letter ("X", "k") is italic, and
        # anything else (values, units, words like TRIG) is upright.
        $plain = ""; $runs = @()
        $tokens = ([string]$ann.text) -split ' '
        for ($ti = 0; $ti -lt $tokens.Count; $ti++) {
            $tk = $tokens[$ti]
            if ($ti -gt 0) { $plain += " " }
            $start = $plain.Length
            # A leading "~" marks a literal token (a net or pad name such as V_LO_RF), drawn
            # upright exactly as written.
            if ($tk.StartsWith("~")) { $plain += $tk.Substring(1); continue }
            # An optional upright numeric coefficient may lead the symbol: "2V_DD" -> 2VDD.
            if ($tk -match '^(\d*)([A-Za-z])_(.+)$' -or $tk -match '^()([A-Z])(\d+)$') {
                $start += $Matches[1].Length
                $plain += $Matches[1] + $Matches[2] + $Matches[3]
                $runs += ,@($start, ($start + 1), "italic")
                $runs += ,@(($start + 1), $plain.Length, "sub")
            } elseif ($tk -match '^(\d*)([A-Za-z])$') {
                # Lone letter, optionally with a coefficient ("2C" -> upright 2, italic C).
                $start += $Matches[1].Length
                $plain += $tk
                $runs += ,@($start, ($start + 1), "italic")
            } else { $plain += $tk }
        }
        $box.Text = $plain
        $ch = $box.Characters; $ch.Begin = 0; $ch.End = $plain.Length; $ch.CharProps(2) = 1
        foreach ($r in $runs) {
            $ch = $box.Characters; $ch.Begin = $r[0]; $ch.End = $r[1]
            if ($r[2] -eq "italic") { $ch.CharProps(2) = 3 } else { $ch.CharProps(4) = 2 }
        }
        $annSize = [string](Get-SpecProp $ann "size" "8 pt")
        for ($ri = 0; $ri -lt $box.RowCount(3); $ri++) { $box.CellsSRC(3, $ri, 7).FormulaU = $annSize }
        $align = [string](Get-SpecProp $ann "align" "center")
        $alignCode = switch ($align) { "left" { 0 } "right" { 2 } default { 1 } }
        $box.Cells("Para.HorzAlign").FormulaU = "$alignCode"
        $box.Cells("LockAspect").FormulaU = "0"
    }

    # ---- dashed group boxes around functional blocks (e.g. "ESD"), heavy stroke, with
    # the block name in bold inside the chosen corner.
    foreach ($g in @(Get-SpecProp $spec "groups" @())) {
        $gb = $page.DrawRectangle([double]$g.x0, [double]$g.y0, [double]$g.x1, [double]$g.y1)
        $gb.Cells("LinePattern").FormulaU = "2"
        $gb.Cells("LineWeight").ResultIU = $componentLineWeight
        $gb.Cells("FillPattern").FormulaU = "0"
        $gl = [string](Get-SpecProp $g "label" "")
        if ($gl) {
            $corner = [string](Get-SpecProp $g "corner" "bottomleft")
            # Box sized to the label (~0.075in per 8pt bold character) so it never wraps.
            $glw = [Math]::Max(0.4, 0.075 * $gl.Length + 0.1)
            $lx = if ($corner -like "*left") { [double]$g.x0 + 0.03 } else { [double]$g.x1 - 0.03 - $glw }
            $ly = if ($corner -like "bottom*") { [double]$g.y0 + 0.02 } else { [double]$g.y1 - 0.18 }
            $t = $page.DrawRectangle($lx, $ly, $lx + $glw, $ly + 0.16)
            $t.Cells("LinePattern").FormulaU = "0"; $t.Cells("FillPattern").FormulaU = "0"
            foreach ($mCell in @("LeftMargin", "RightMargin", "TopMargin", "BottomMargin")) { $t.Cells($mCell).FormulaU = "0 pt" }
            $t.Text = $gl
            $t.Cells("Char.Style").FormulaU = "1"
            $t.Cells("Char.Size").FormulaU = [string](Get-SpecProp $g "size" "8 pt")
            $t.Cells("Para.HorzAlign").FormulaU = if ($corner -like "*left") { "0" } else { "2" }
        }
    }

    # ---- validate the geometry that actually landed in the document
    $segLengths = @()
    foreach ($w in $drawn) {
        $idx = 0
        foreach ($seg in $w.Shapes) {
            $idx++
            $bx = $seg.Cells("BeginX").ResultIU; $by = $seg.Cells("BeginY").ResultIU
            $ex = $seg.Cells("EndX").ResultIU;   $ey = $seg.Cells("EndY").ResultIU
            $dx = [Math]::Abs($ex - $bx); $dy = [Math]::Abs($ey - $by)
            if ($dx -gt $EPS -and $dy -gt $EPS) {
                $problems += "DIAGONAL: $($w.Label) seg$idx dx=$([Math]::Round($dx,4)) dy=$([Math]::Round($dy,4))"
            }
            $len = $dx + $dy
            if ($len -gt $EPS) { $segLengths += $len }
        }
    }
    # 2.5x rather than 2x: JSSC-style labels are large (8 pt bold), and a net name has to
    # fit along the wire it names, so runs need a little more room than the bare symbols.
    $lengthCap = $maxSymbolDim * 2.5
    foreach ($w in $drawn) {
        # A wire marked "return": true is a global feedback path brought back along its
        # own row (outputs stay on the right edge, inputs on the left), so it spans the
        # figure by design and is exempt from the length cap.
        if ($w.Return) { continue }
        $idx = 0
        foreach ($seg in $w.Shapes) {
            $idx++
            $len = [Math]::Abs($seg.Cells("EndX").ResultIU - $seg.Cells("BeginX").ResultIU) + `
                   [Math]::Abs($seg.Cells("EndY").ResultIU - $seg.Cells("BeginY").ResultIU)
            if ($len -gt $lengthCap) {
                $problems += "LONG SEGMENT: $($w.Label) seg$idx len=$([Math]::Round($len,3))in > cap $([Math]::Round($lengthCap,3))in (max symbol dim $([Math]::Round($maxSymbolDim,3))in)"
            }
        }
    }

    # ---- check: every wire is stroked at the intended wire weight (symbol weight x
    # wireWeightRatio). Easy to break - any new DrawLine call picks up the page default.
    $lwTol = 0.0005
    $wireWeights = @()
    foreach ($w in $drawn) {
        $idx = 0
        foreach ($seg in $w.Shapes) {
            $idx++
            $lw = $seg.Cells("LineWeight").ResultIU
            $wireWeights += $lw
            if ([Math]::Abs($lw - $wireLineWeight) -gt $lwTol) {
                $problems += "LINE WEIGHT: $($w.Label) seg$idx is $([Math]::Round($lw,4))in, wires should be $([Math]::Round($wireLineWeight,4))in"
            }
        }
    }

    # ---- check: the wires actually connect.
    # Three distinct ways a route can look right in the source and still be broken:
    #   1. consecutive segments of one wire not meeting (a hairline gap at a corner),
    #   2. a terminal segment not landing on the pin coordinate it was routed to - the
    #      post-glue re-squaring pass above moves endpoints, so this is a live risk,
    #   3. the end landing on the pin visually but never being GLUED to it, which looks
    #      identical on paper yet falls apart the moment the user drags the component.
    $joinTol = 0.002
    # A pin within half a stroke width of the drawn geometry is touching it as far as the
    # reader is concerned; beyond that a gap becomes visible on the page.
    $symbolTouchTol = [Math]::Max(0.012, $componentLineWeight * 0.6)
    $gluedEnds = 0
    $expectedGlued = 0
    foreach ($w in $drawn) {
        $segs = @($w.Shapes)
        if ($segs.Count -eq 0) { $problems += "UNCONNECTED: $($w.Label) produced no segments"; continue }

        for ($i = 0; $i -lt $segs.Count - 1; $i++) {
            $ex = $segs[$i].Cells("EndX").ResultIU;     $ey = $segs[$i].Cells("EndY").ResultIU
            $bx = $segs[$i+1].Cells("BeginX").ResultIU; $by = $segs[$i+1].Cells("BeginY").ResultIU
            $gap = Get-PointDistance $ex $ey $bx $by
            if ($gap -gt $joinTol) {
                $problems += "GAP: $($w.Label) between seg$($i+1) and seg$($i+2) is $([Math]::Round($gap,4))in"
            }
        }

        $ends = @(
            @{ Seg = $segs[0]; End = "Begin"; Pos = $w.FromPos; IsPin = $w.FromIsPin; Shape = $w.FromShape; Which = "start" },
            @{ Seg = $segs[$segs.Count-1]; End = "End"; Pos = $w.ToPos; IsPin = $w.ToIsPin; Shape = $w.ToShape; Which = "finish" }
        )
        foreach ($e in $ends) {
            $px = $e.Seg.Cells("$($e.End)X").ResultIU
            $py = $e.Seg.Cells("$($e.End)Y").ResultIU
            $off = Get-PointDistance $px $py $e.Pos[0] $e.Pos[1]
            if ($off -gt $joinTol) {
                $target = if ($e.IsPin) { "its pin" } else { "its junction" }
                $problems += "UNCONNECTED: $($w.Label) $($e.Which) is $([Math]::Round($off,4))in away from $target"
            }
            if ($e.IsPin) {
                $expectedGlued++
                if (Test-EndGlued $e.Seg $e.End) { $gluedEnds++ }
                else { $problems += "UNGLUED: $($w.Label) $($e.Which) sits on the pin but is not glued to it" }

                # The pin coordinate itself can be wrong. Several masters in this stencil
                # carry a formal Connection Point that is nowhere near their drawn lead -
                # `res` had one 0.083in past the end of its resistor body - and a wire
                # routed to it lands in empty space with a visible gap, while every other
                # check still passes because the wire did go exactly where it was asked.
                # So ask Visio whether the point is actually on the symbol.
                $hit = -1
                try { $hit = $e.Shape.HitTest($e.Pos[0], $e.Pos[1], $symbolTouchTol) } catch { $hit = -1 }
                if ($hit -eq 0) {
                    $problems += "GAP AT SYMBOL: $($w.Label) $($e.Which) pin is not on the symbol's drawn geometry - fix that master's pin in pin_overrides.json"
                } elseif ($hit -lt 0) {
                    $problems += "GAP AT SYMBOL: $($w.Label) $($e.Which) could not be hit-tested against its symbol"
                }
            }
        }
    }

    # ---- check: every junction point really has wire ends meeting on it, and enough of
    # them to be a junction at all. A 2-end "junction" is just a corner the spec author
    # thought was a node, and it silently produces no dot - so flag it rather than let it
    # read as an unconnected crossing.
    foreach ($j in $junctions.Values) {
        if ($j.Ends -lt 2) {
            $problems += "UNCONNECTED: junction '$($j.Id)' has $($j.Ends) wire end(s) on it"
        } elseif ($j.Ends -eq 2) {
            $problems += "JUNCTION: '$($j.Id)' joins only 2 wire ends, so no dot is drawn - make it a plain corner or wire a third end to it"
        }
    }

    # ---- one font for every piece of text on the page (annotations and any text inside
    # the masters' sub-shapes), on every character run. JSSC style: bold Arial.
    $fontName = [string](Get-SpecProp $spec "font" "Arial")
    $fontId = $doc.Fonts.Item($fontName).ID
    function Set-FontDeep($shp) {
        try { for ($ri = 0; $ri -lt $shp.RowCount(3); $ri++) { $shp.CellsSRC(3, $ri, 0).FormulaU = "$fontId" } } catch { }
        foreach ($sub in $shp.Shapes) { Set-FontDeep $sub }
    }
    foreach ($shp in $page.Shapes) { Set-FontDeep $shp }

    # ---- crop page to the drawing so the exported PDF is dense and reviewable
    try { $page.ResizeToFitContents() } catch { }

    $outDir = Split-Path $spec.outputPath -Parent
    if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }
    $doc.SaveAs($spec.outputPath)

    if (-not $SkipPdf) {
        $pdfPath = [System.IO.Path]::ChangeExtension($spec.outputPath, ".pdf")
        # ExportAsFixedFormat(visFixedFormatPDF=1, path, visDocExIntentPrint=1, visPrintAll=0)
        $doc.ExportAsFixedFormat(1, $pdfPath, 1, 0)
        # Visio strokes a page-outline box into every PDF; strip it.
        python "$PSScriptRoot\strip_pdf_page_border.py" $pdfPath
        Write-Output "PDF: $pdfPath"
    }

    if (-not $SkipSvg) {
        $svgPath = [System.IO.Path]::ChangeExtension($spec.outputPath, ".svg")
        # Page.Export picks the filter from the extension
        $page.Export($svgPath)
        Write-Output "SVG: $svgPath"
    }

    $doc.Saved = $true
    $doc.Close(); Release-ComObject $doc; $doc = $null

    $verifyDoc = $visio.Documents.Open($spec.outputPath)
    $shapeCount = $verifyDoc.Pages.Item(1).Shapes.Count

    $stat = $segLengths | Measure-Object -Minimum -Maximum -Average
    Write-Output "saved:    $($spec.outputPath)"
    Write-Output "reopened: OK, $shapeCount shapes"
    Write-Output ("segments: {0}  len min/avg/max = {1}/{2}/{3} in   (max symbol dim {4} in)" -f `
        $segLengths.Count, [Math]::Round($stat.Minimum,3), [Math]::Round($stat.Average,3), `
        [Math]::Round($stat.Maximum,3), [Math]::Round($maxSymbolDim,3))
    $wwStat = $wireWeights | Measure-Object -Minimum -Maximum
    Write-Output ("strokes:  symbols {0} in, wires {1}-{2} in   glued ends {3}/{4}" -f `
        [Math]::Round($componentLineWeight,4), [Math]::Round($wwStat.Minimum,4), `
        [Math]::Round($wwStat.Maximum,4), $gluedEnds, $expectedGlued)
    if ($problems.Count -eq 0) {
        Write-Output "checks:   PASS (no diagonals, no over-long segments, wire/symbol weights as intended, all ends joined and glued)"
    } else {
        Write-Output "checks:   FAIL ($($problems.Count))"
        foreach ($p in $problems) { Write-Output "  - $p" }
    }
}
finally {
    if ($session) {
        $docs = @($doc, $verifyDoc, $stencil) | Where-Object { $_ }
        $report = Close-VisioSession -Session $session -Documents $docs
        if ($report.StillAlive.Count -gt 0) {
            Write-Warning "Visio PID(s) $($report.StillAlive -join ',') could not be stopped."
        }
        Write-Output "cleanup:  spawned=[$($report.OwnedPids -join ',')] stopped=[$($report.ForceStopped -join ',')] left-alone=[$($report.UntouchedPids -join ',')]"
    }
}
