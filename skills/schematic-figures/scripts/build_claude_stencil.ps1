<#
.SYNOPSIS
  Builds Claude's own stencil (assets\ClaudeStencil.vssx) as a copy of the user's
  assets\BaseStencil.vssx with the masters restyled to the Galal & Razavi JSSC 2003 figure
  style. The user's stencil is only ever read, never edited.

  Changes made to the copy:
    - VDD: the slanted supply bar is made a horizontal bar, level with the top of the stem.
    - Every leaf stroke in every master is set to one symbol weight (-SymbolWeight), so
      the symbols read as one family, heavier than the thin wires the generator draws.
    - Leads on hand-verified pins, and all of the Node terminal marker, get the wire weight.
    - Added masters: DiffAmpM (op-amp with '-' on top), Pad (boxed-X bond pad),
      SwitchOpen and SwitchClosed (SPST with separate thin leads), VDCsym (DC source with
      drawn, centred +/- signs), PadThru (in-line pad), Block (labelled box), VACsym (sine source),
      Inv / Buf (inverter / buffer with supply leads), NMOS4 / PMOS4 (FET with body pin).
      Add further reusable blocks here, each with an entry in pin_overrides.json.
#>
param(
    [string]$SourcePath,
    [string]$OutPath,
    [double]$SymbolWeight = 0.0208,
    [double]$WireRatio = 0.667   # 1 pt wires against 1.5 pt symbols
)
$script:leads = 0
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\visio_session.ps1"
$assets = (Resolve-Path "$PSScriptRoot\..\assets").Path
if (-not $SourcePath) { $SourcePath = "$assets\BaseStencil.vssx" }
if (-not $OutPath)    { $OutPath    = "$assets\ClaudeStencil.vssx" }

Copy-Item $SourcePath $OutPath -Force
$s = New-VisioSession
$st = $null
try {
    $st = $s.App.Documents.OpenEx($OutPath, 4 + 32)   # docked + visOpenRW (stencils default to read-only)
    function Set-LeafWeight($shp) {
        if ($shp.Shapes.Count -gt 0) { foreach ($c in $shp.Shapes) { Set-LeafWeight $c } }
        elseif ($shp.Cells("LinePattern").ResultIU -ne 0) { $shp.Cells("LineWeight").FormulaU = "$SymbolWeight in" }
    }
    # Leads: a straight 1D leaf line with an end on a hand-verified pin is a lead, not
    # body, so it gets the thin wire weight and the body stays heavy (as in the paper).
    $ov = (Get-Content (Join-Path $PSScriptRoot "..\references\pin_overrides.json") -Raw -Encoding UTF8 | ConvertFrom-Json).masters
    function Get-Leaves($shp) {
        if ($shp.Shapes.Count -gt 0) { foreach ($c in $shp.Shapes) { Get-Leaves $c } } else { $shp }
    }
    foreach ($m in $st.Masters) {
        $mc = $m.Open()
        foreach ($shp in $mc.Shapes) {
            Set-LeafWeight $shp
            # Node (terminal marker): circle and lead are drawn at the wire weight, so the
            # terminal reads as part of the wire rather than a heavy symbol.
            if ($m.Name -eq "Node") {
                foreach ($leaf in @(Get-Leaves $shp)) { if ($leaf.Cells("LinePattern").ResultIU -ne 0) { $leaf.Cells("LineWeight").FormulaU = "$($SymbolWeight * $WireRatio) in"; $script:leads++ } }
            }
            $mo = $ov.PSObject.Properties[$m.Name]
            if ($mo -and $mo.Value.pins) {
                $ox = $shp.Cells("PinX").ResultIU - $shp.Cells("LocPinX").ResultIU
                $oy = $shp.Cells("PinY").ResultIU - $shp.Cells("LocPinY").ResultIU
                $pins = @($mo.Value.pins)
                foreach ($leaf in @(Get-Leaves $shp)) {
                    if (-not $leaf.OneD -or $leaf -eq $shp) { continue }
                    $par = $leaf.Parent
                    $ends = @(@($leaf.Cells("BeginX").ResultIU, $leaf.Cells("BeginY").ResultIU), @($leaf.Cells("EndX").ResultIU, $leaf.Cells("EndY").ResultIU))
                    $isLead = $false
                    foreach ($e in $ends) {
                        $px = 0.0; $py = 0.0
                        $par.XYToPage($e[0], $e[1], [ref]$px, [ref]$py)
                        foreach ($p in $pins) {
                            if ([Math]::Abs(($px - $ox) - [double]$p.x) -lt 0.01 -and [Math]::Abs(($py - $oy) - [double]$p.y) -lt 0.01) { $isLead = $true }
                        }
                    }
                    if ($isLead) { $leaf.Cells("LineWeight").FormulaU = "$($SymbolWeight * $WireRatio) in"; $script:leads++ }
                }
            }
            if ($m.Name -eq "VDD") {
                $stem = $shp.Shapes.Item(1); $bar = $shp.Shapes.Item(2)
                $y = $stem.Cells("BeginY").ResultIU
                $bar.Cells("BeginY").FormulaU = "$y in"
                $bar.Cells("EndY").FormulaU = "$y in"
            }
        }
        $mc.Close()
    }
    # FET gate clearance: the gate plate must clear the channel bar by at least one symbol
    # stroke (centre spacing >= 2 x SymbolWeight), or at the heavy symbol weight the two
    # bars merge into one. NMOS/PMOS (0.024in) and NMOS2/PMOS2 (0.030in) were too close.
    # The plate moves toward the gate pin; the gate lead is shortened to meet it, so the
    # pin and the footprint are unchanged. Formulas of the form Sheet.N!Width*k keep scaling.
    $minGap = 2 * $SymbolWeight
    function Set-X($cell, $newX) {
        $f = $cell.FormulaU; $old = $cell.ResultIU
        if ($f -match '^(.+!Width)\*([\d.Ee-]+)$') { $cell.FormulaU = "$($Matches[1])*$([double]$Matches[2] * $newX / $old)" }
        else { $cell.FormulaU = "$newX in" }
    }
    foreach ($name in @("NMOS", "PMOS", "NMOS2", "PMOS2", "NMOS3")) {
        $m = $st.Masters.Item($name); $mc = $m.Open()
        $leaves = @(foreach ($shp in $mc.Shapes) { Get-Leaves $shp }) | Where-Object { $_.OneD }
        $vert = @($leaves | Where-Object { [Math]::Abs($_.Cells("BeginX").ResultIU - $_.Cells("EndX").ResultIU) -lt 1e-4 -and $_.Cells("BeginX").ResultIU -gt 0.005 } | Sort-Object { $_.Cells("BeginX").ResultIU })
        $plate = $vert[0]; $chan = $vert[1]
        $px = $plate.Cells("BeginX").ResultIU; $cx = $chan.Cells("BeginX").ResultIU
        if ($cx - $px -lt $minGap - 1e-4) {
            $nx = $cx - $minGap
            foreach ($l in $leaves) { foreach ($c in "BeginX", "EndX") { if ([Math]::Abs($l.Cells($c).ResultIU - $px) -lt 1e-4) { Set-X $l.Cells($c) $nx } } }
            "  ${name}: gate plate x $([Math]::Round($px,4)) -> $([Math]::Round($nx,4)) (channel $([Math]::Round($cx,4)))"
        } else { "  ${name}: gate clearance ok ($([Math]::Round($cx - $px,4)) in)" }
        $mc.Close()
    }

    # DiffAmpM: DiffAmp with the inverting input on top. Flipping DiffAmp in a drawing
    # doesn't work - its '+' and '_' glyphs are text boxes that don't mirror, so both
    # end up in the lower half. Swap the glyph boxes instead (the '_' baseline sits low
    # in its box, so each box moves by the 0.15in pin pitch).
    $old = $null; try { $old = $st.Masters.Item("DiffAmpM") } catch { }
    if ($old) { $old.Delete() }
    $dm = $st.Drop($st.Masters.Item("DiffAmp"), 0, 0)
    $dm.Name = "DiffAmpM"; $dm.NameU = "DiffAmpM"
    $mc = $dm.Open()
    foreach ($g in $mc.Shapes.Item(1).Shapes) {
        if ($g.Text -eq "+") { $g.Cells("PinY").FormulaU = "$($g.Cells('PinY').ResultIU - 0.15) in" }
        elseif ($g.Text -eq "_") { $g.Cells("PinY").FormulaU = "$($g.Cells('PinY').ResultIU + 0.15) in" }
    }
    $mc.Close()

    # Pad: bond pad drawn as in Galal & Razavi (a square with an X), heavy stroke, one
    # connection point at top centre where the wire comes down into it.
    $old = $null; try { $old = $st.Masters.Item("Pad") } catch { }
    if ($old) { $old.Delete() }
    $tmp = $s.App.Documents.Add("")
    $pg = $tmp.Pages.Item(1)
    $P = 0.15
    $parts = @($pg.DrawRectangle(1, 1, 1 + $P, 1 + $P), $pg.DrawLine(1, 1, 1 + $P, 1 + $P), $pg.DrawLine(1, 1 + $P, 1 + $P, 1))
    foreach ($p in $parts) { $p.Cells("LineWeight").FormulaU = "$SymbolWeight in"; $p.Cells("FillPattern").FormulaU = "0" }
    $sel = $pg.CreateSelection(1)   # visSelTypeAll: the three parts are all that is on this page
    $grp = $sel.Group()
    [void]$grp.AddSection(7); [void]$grp.AddRow(7, -2, 0)
    $grp.CellsSRC(7, 0, 0).FormulaU = "Width*0.5"; $grp.CellsSRC(7, 0, 1).FormulaU = "Height"
    $pm = $st.Masters.Drop($grp, 0, 0)
    $pm.Name = "Pad"; $pm.NameU = "Pad"
    $tmp.Saved = $true; $tmp.Close()

    # PadThru: the same boxed-X pad with pins on the left and right edges, for a line
    # that passes through a pad (e.g. a control signal leaving a chip).
    $old = $null; try { $old = $st.Masters.Item("PadThru") } catch { }
    if ($old) { $old.Delete() }
    $tmp = $s.App.Documents.Add("")
    $pg = $tmp.Pages.Item(1)
    $Q = 0.15   # not $P: PowerShell names are case-insensitive, and the Pad loop's $p overwrote it
    $parts = @($pg.DrawRectangle(1, 1, 1 + $Q, 1 + $Q), $pg.DrawLine(1, 1, 1 + $Q, 1 + $Q), $pg.DrawLine(1, 1 + $Q, 1 + $Q, 1))
    foreach ($part in $parts) { $part.Cells("LineWeight").FormulaU = "$SymbolWeight in"; $part.Cells("FillPattern").FormulaU = "0" }
    $grp = $pg.CreateSelection(1).Group()
    [void]$grp.AddSection(7)
    foreach ($x in @(0, 1)) { [void]$grp.AddRow(7, -2, 0) }
    $grp.CellsSRC(7, 0, 0).FormulaU = "0 in";  $grp.CellsSRC(7, 0, 1).FormulaU = "Height*0.5"
    $grp.CellsSRC(7, 1, 0).FormulaU = "Width"; $grp.CellsSRC(7, 1, 1).FormulaU = "Height*0.5"
    $pm = $st.Masters.Drop($grp, 0, 0)
    $pm.Name = "PadThru"; $pm.NameU = "PadThru"
    $tmp.Saved = $true; $tmp.Close()

    # Block: generic labelled box (modulator, instrument), white fill, pins mid-side.
    $old = $null; try { $old = $st.Masters.Item("Block") } catch { }
    if ($old) { $old.Delete() }
    $tmp = $s.App.Documents.Add("")
    $pg = $tmp.Pages.Item(1)
    $b = $pg.DrawRectangle(1, 1, 1.3, 1.18)
    $b.Cells("LineWeight").FormulaU = "$SymbolWeight in"
    $b.Cells("FillForegnd").FormulaU = "RGB(255,255,255)"; $b.Cells("FillPattern").FormulaU = "1"
    [void]$b.AddSection(7)
    foreach ($x in 0..3) { [void]$b.AddRow(7, -2, 0) }
    $cp = @(@("0 in", "Height*0.5"), @("Width", "Height*0.5"), @("Width*0.5", "Height"), @("Width*0.5", "0 in"))
    for ($i = 0; $i -lt 4; $i++) { $b.CellsSRC(7, $i, 0).FormulaU = $cp[$i][0]; $b.CellsSRC(7, $i, 1).FormulaU = $cp[$i][1] }
    $pm = $st.Masters.Drop($b, 0, 0)
    $pm.Name = "Block"; $pm.NameU = "Block"
    $tmp.Saved = $true; $tmp.Close()

    # SwitchOpen / SwitchClosed: SPST switch redrawn from the stencil's Switch, whose left
    # lead is fused into the blade polyline (so it can't be thinned). Separate leads (thin
    # via pin_overrides), filled contacts, heavy blade. Same footprint pins in both.
    foreach ($sw in @(@("SwitchOpen", 0.1993, 0.125), @("SwitchClosed", 0.209, 0.0098))) {
        $old = $null; try { $old = $st.Masters.Item($sw[0]) } catch { }
        if ($old) { $old.Delete() }
        $tmp = $s.App.Documents.Add("")
        $pg = $tmp.Pages.Item(1)
        $r = 0.0098; $Y = 1 + $r; $xl = 1.0517; $xr = 1.209
        $parts = @(
            $pg.DrawLine(1, $Y, $xl - $r, $Y), $pg.DrawLine($xr + $r, $Y, 1.25, $Y),
            $pg.DrawOval($xl - $r, $Y - $r, $xl + $r, $Y + $r), $pg.DrawOval($xr - $r, $Y - $r, $xr + $r, $Y + $r),
            $pg.DrawLine($xl, $Y, 1 + $sw[1], $Y + $sw[2]))
        foreach ($p in $parts) { $p.Cells("LineWeight").FormulaU = "$SymbolWeight in" }
        # The lead-thinning pass above ran before these masters existed, so thin here.
        foreach ($p in $parts[0..1]) { $p.Cells("LineWeight").FormulaU = "$($SymbolWeight * $WireRatio) in" }
        foreach ($p in $parts[2..3]) { $p.Cells("FillForegnd").FormulaU = "RGB(0,0,0)"; $p.Cells("FillPattern").FormulaU = "1" }
        $grp = $pg.CreateSelection(1).Group()
        [void]$grp.AddSection(7)
        foreach ($x in @(0, 1)) { [void]$grp.AddRow(7, -2, 0) }
        $grp.CellsSRC(7, 0, 0).FormulaU = "0 in";    $grp.CellsSRC(7, 0, 1).FormulaU = "$r in"
        $grp.CellsSRC(7, 1, 0).FormulaU = "Width";   $grp.CellsSRC(7, 1, 1).FormulaU = "$r in"
        "  $($sw[0]): w=$($grp.Cells('Width').ResultIU) h=$($grp.Cells('Height').ResultIU)"
        $pm = $st.Masters.Drop($grp, 0, 0)
        $pm.Name = $sw[0]; $pm.NameU = $sw[0]
        $tmp.Saved = $true; $tmp.Close()
    }
    # VDCsym: DC source redrawn symmetric. The stencil's VDC uses '+'/'-' text glyphs whose
    # boxes sit off the circle's axis (and '-' rides low in its box), so the signs look
    # askew. Here the signs are drawn lines, centred on the axis at +/- D/4 from the centre,
    # and the circle fills the group exactly. 0.2in across: at VDC's 0.117in the plus sign
    # cannot sit at +D/4 without touching the circle.
    $old = $null; try { $old = $st.Masters.Item("VDCsym") } catch { }
    if ($old) { $old.Delete() }
    $tmp = $s.App.Documents.Add("")
    $pg = $tmp.Pages.Item(1)
    $D = 0.2; $cx = 1 + $D / 2; $cy = 1 + $D / 2; $a = 0.02; $o = $D / 4
    $circ = $pg.DrawOval(1, 1, 1 + $D, 1 + $D)
    $circ.Cells("LineWeight").FormulaU = "$SymbolWeight in"
    $circ.Cells("FillForegnd").FormulaU = "RGB(255,255,255)"; $circ.Cells("FillPattern").FormulaU = "1"
    $signs = @($pg.DrawLine($cx - $a, $cy + $o, $cx + $a, $cy + $o), $pg.DrawLine($cx, $cy + $o - $a, $cx, $cy + $o + $a),
               $pg.DrawLine($cx - $a, $cy - $o, $cx + $a, $cy - $o))
    foreach ($p in $signs) { $p.Cells("LineWeight").FormulaU = "$($SymbolWeight * $WireRatio) in" }
    $grp = $pg.CreateSelection(1).Group()
    [void]$grp.AddSection(7)
    foreach ($x in @(0, 1)) { [void]$grp.AddRow(7, -2, 0) }
    $grp.CellsSRC(7, 0, 0).FormulaU = "Width*0.5"; $grp.CellsSRC(7, 0, 1).FormulaU = "Height"
    $grp.CellsSRC(7, 1, 0).FormulaU = "Width*0.5"; $grp.CellsSRC(7, 1, 1).FormulaU = "0 in"
    "  VDCsym: w=$($grp.Cells('Width').ResultIU) h=$($grp.Cells('Height').ResultIU)"
    $pm = $st.Masters.Drop($grp, 0, 0)
    $pm.Name = "VDCsym"; $pm.NameU = "VDCsym"
    $tmp.Saved = $true; $tmp.Close()

    # VACsym: AC source, same 0.2in circle as VDCsym with one sine period drawn inside.
    $old = $null; try { $old = $st.Masters.Item("VACsym") } catch { }
    if ($old) { $old.Delete() }
    $tmp = $s.App.Documents.Add("")
    $pg = $tmp.Pages.Item(1)
    $circ = $pg.DrawOval(1, 1, 1 + $D, 1 + $D)
    $circ.Cells("LineWeight").FormulaU = "$SymbolWeight in"
    $circ.Cells("FillForegnd").FormulaU = "RGB(255,255,255)"; $circ.Cells("FillPattern").FormulaU = "1"
    $xy = New-Object 'double[]' 50
    for ($i = 0; $i -lt 25; $i++) {
        $t = $i / 24.0
        $xy[2 * $i] = $cx - 0.06 + 0.12 * $t
        $xy[2 * $i + 1] = $cy + 0.03 * [Math]::Sin(2 * [Math]::PI * $t)
    }
    $wave = $pg.DrawPolyline($xy, 0)
    $wave.Cells("LineWeight").FormulaU = "$($SymbolWeight * $WireRatio) in"
    $grp = $pg.CreateSelection(1).Group()
    [void]$grp.AddSection(7)
    foreach ($x in @(0, 1)) { [void]$grp.AddRow(7, -2, 0) }
    $grp.CellsSRC(7, 0, 0).FormulaU = "Width*0.5"; $grp.CellsSRC(7, 0, 1).FormulaU = "Height"
    $grp.CellsSRC(7, 1, 0).FormulaU = "Width*0.5"; $grp.CellsSRC(7, 1, 1).FormulaU = "0 in"
    "  VACsym: w=$($grp.Cells('Width').ResultIU) h=$($grp.Cells('Height').ResultIU)"
    $pm = $st.Masters.Drop($grp, 0, 0)
    $pm.Name = "VACsym"; $pm.NameU = "VACsym"
    $tmp.Saved = $true; $tmp.Close()

    # Inv / Buf: logic inverter (output bubble) and buffer, each with thin supply leads
    # on the slanted edges at x=0.10 so the triangle can sit between two rails (CMOS
    # driver chains, stacked-supply drivers). Triangle 0.26 x 0.30; in/out at mid-height.
    foreach ($ib in @(@("Inv", $true), @("Buf", $false))) {
        $old = $null; try { $old = $st.Masters.Item($ib[0]) } catch { }
        if ($old) { $old.Delete() }
        $tmp = $s.App.Documents.Add("")
        $pg = $tmp.Pages.Item(1)
        $tri = $pg.DrawPolyline([double[]]@(1, 1.06, 1, 1.36, 1.26, 1.21, 1, 1.06), 0)
        $tri.Cells("LineWeight").FormulaU = "$SymbolWeight in"; $tri.Cells("FillPattern").FormulaU = "0"
        $sl = @($pg.DrawLine(1.10, 1 + 0.36 - 0.15 * 0.10 / 0.26, 1.10, 1.42), $pg.DrawLine(1.10, 1 + 0.06 + 0.15 * 0.10 / 0.26, 1.10, 1))
        foreach ($l in $sl) { $l.Cells("LineWeight").FormulaU = "$($SymbolWeight * $WireRatio) in" }
        $outX = 0.26
        if ($ib[1]) {
            $bub = $pg.DrawOval(1.26, 1.185, 1.31, 1.235)
            $bub.Cells("LineWeight").FormulaU = "$SymbolWeight in"; $bub.Cells("FillPattern").FormulaU = "0"
            $outX = 0.31
        }
        $grp = $pg.CreateSelection(1).Group()
        "  $($ib[0]): w=$($grp.Cells('Width').ResultIU) h=$($grp.Cells('Height').ResultIU) (out at x=$outX)"
        $pm = $st.Masters.Drop($grp, 0, 0)
        $pm.Name = $ib[0]; $pm.NameU = $ib[0]
        $tmp.Saved = $true; $tmp.Close()
    }

    # NMOS4 / PMOS4: NMOS2 / PMOS2 with a body terminal - a thin lead from the channel
    # bar's midpoint out to the right, clear of the drain/source legs (which only run
    # above y=0.20 and below y=0.05). Gate/drain/source pins are unchanged.
    foreach ($f in @(@("NMOS4", "NMOS2"), @("PMOS4", "PMOS2"))) {
        $old = $null; try { $old = $st.Masters.Item($f[0]) } catch { }
        if ($old) { $old.Delete() }
        $tmp = $s.App.Documents.Add("")
        $pg = $tmp.Pages.Item(1)
        $fet = $pg.Drop($st.Masters.Item($f[1]), 2, 2)
        $x0 = $fet.Cells("PinX").ResultIU - $fet.Cells("LocPinX").ResultIU
        $y0 = $fet.Cells("PinY").ResultIU - $fet.Cells("LocPinY").ResultIU
        $chan = @(Get-Leaves $fet | Where-Object { $_.OneD -and [Math]::Abs($_.Cells("BeginX").ResultIU - $_.Cells("EndX").ResultIU) -lt 1e-4 } | Sort-Object { $_.Cells("BeginX").ResultIU })[1]
        $cx = 0.0; $cy = 0.0; $chan.Parent.XYToPage($chan.Cells("BeginX").ResultIU, 0, [ref]$cx, [ref]$cy)
        $body = $pg.DrawLine($cx, $y0 + 0.125, $x0 + 0.30, $y0 + 0.125)
        $body.Cells("LineWeight").FormulaU = "$($SymbolWeight * $WireRatio) in"
        $grp = $pg.CreateSelection(1).Group()
        "  $($f[0]): w=$($grp.Cells('Width').ResultIU) h=$($grp.Cells('Height').ResultIU) channel x=$([Math]::Round($cx - $x0,4))"
        $pm = $st.Masters.Drop($grp, 0, 0)
        $pm.Name = $f[0]; $pm.NameU = $f[0]
        $tmp.Saved = $true; $tmp.Close()
    }
    # FDAmp: fully differential amplifier, 0.4 x 0.4 triangle. Drawn +/- signs on both
    # input (left edge) and output (thin leads off the slanted edges to the apex x) pairs,
    # + on top. Extra pins: 'in' mid-left (single-ended use), 'top'/'bot' on the slanted
    # edges at x=0.16 for control/supply/reference lines.
    $old = $null; try { $old = $st.Masters.Item("FDAmp") } catch { }
    if ($old) { $old.Delete() }
    $tmp = $s.App.Documents.Add("")
    $pg = $tmp.Pages.Item(1)
    $tri = $pg.DrawPolyline([double[]]@(1, 1, 1, 1.4, 1.4, 1.2, 1, 1), 0)
    $tri.Cells("LineWeight").FormulaU = "$SymbolWeight in"
    $tri.Cells("FillForegnd").FormulaU = "RGB(255,255,255)"; $tri.Cells("FillPattern").FormulaU = "1"
    $thin = @($pg.DrawLine(1.28, 1.26, 1.4, 1.26), $pg.DrawLine(1.28, 1.14, 1.4, 1.14))
    $a = 0.02; $b = 0.015
    $thin += @($pg.DrawLine(1.06 - $a, 1.3, 1.06 + $a, 1.3), $pg.DrawLine(1.06, 1.3 - $a, 1.06, 1.3 + $a), $pg.DrawLine(1.06 - $a, 1.1, 1.06 + $a, 1.1),
               $pg.DrawLine(1.21 - $b, 1.25, 1.21 + $b, 1.25), $pg.DrawLine(1.21, 1.25 - $b, 1.21, 1.25 + $b), $pg.DrawLine(1.21 - $b, 1.15, 1.21 + $b, 1.15))
    foreach ($l in $thin) { $l.Cells("LineWeight").FormulaU = "$($SymbolWeight * $WireRatio) in" }
    $grp = $pg.CreateSelection(1).Group()
    "  FDAmp: w=$($grp.Cells('Width').ResultIU) h=$($grp.Cells('Height').ResultIU)"
    $pm = $st.Masters.Drop($grp, 0, 0)
    $pm.Name = "FDAmp"; $pm.NameU = "FDAmp"
    $tmp.Saved = $true; $tmp.Close()

    # MixerD: mixer circle with an X, 0.3in across, white fill. Differential RF in and IF
    # out pins sit on the circle at +/-0.06 from the axis, LO enters from below.
    $old = $null; try { $old = $st.Masters.Item("MixerD") } catch { }
    if ($old) { $old.Delete() }
    $tmp = $s.App.Documents.Add("")
    $pg = $tmp.Pages.Item(1)
    $circ = $pg.DrawOval(1, 1, 1.3, 1.3)
    $circ.Cells("LineWeight").FormulaU = "$SymbolWeight in"
    $circ.Cells("FillForegnd").FormulaU = "RGB(255,255,255)"; $circ.Cells("FillPattern").FormulaU = "1"
    $k = 0.15 * [Math]::Sqrt(0.5)
    $xs = @($pg.DrawLine(1.15 - $k, 1.15 - $k, 1.15 + $k, 1.15 + $k), $pg.DrawLine(1.15 - $k, 1.15 + $k, 1.15 + $k, 1.15 - $k))
    foreach ($l in $xs) { $l.Cells("LineWeight").FormulaU = "$SymbolWeight in" }
    $grp = $pg.CreateSelection(1).Group()
    "  MixerD: w=$($grp.Cells('Width').ResultIU) h=$($grp.Cells('Height').ResultIU)"
    $pm = $st.Masters.Drop($grp, 0, 0)
    $pm.Name = "MixerD"; $pm.NameU = "MixerD"
    $tmp.Saved = $true; $tmp.Close()

    $st.RemovePersonalInformation = $true   # keep the author's name out of the file
    $st.Save()
    "saved: $OutPath ($($st.Masters.Count) masters, $script:leads lead lines thinned)"
} finally {
    $r = Close-VisioSession -Session $s -Documents @($st)
    "cleanup: $($r | ConvertTo-Json -Compress)"
}

