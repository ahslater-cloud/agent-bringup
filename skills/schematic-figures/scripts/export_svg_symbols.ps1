# Step 1 of the SVG symbol library (assets\ClaudeSymbols.svg). Then:
#   py -3 build_svg_symbols.py $env:TEMP\csm "..\assets\ClaudeSymbols.svg"
# OutDir must be a short path - Visio Export fails on long ones.
param([string]$Stencil,
      [string]$OutDir)
# One page per master, page = shape bbox + 0.5 in margin, shape lower-left at (0.5, 0.5) in, so
# the exported SVG frame maps exactly onto the master's local frame.
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\visio_session.ps1"
if (-not $Stencil) { $Stencil = (Resolve-Path "$PSScriptRoot\..\assets\ClaudeStencil.vssx").Path }
New-Item -ItemType Directory -Force $OutDir | Out-Null
$s = New-VisioSession
$st = $null; $doc = $null
$meta = @()
try {
    $st = $s.App.Documents.OpenEx($Stencil, 2 + 4)
    $doc = $s.App.Documents.Add("")
    foreach ($m in $st.Masters) {
        $pg = $doc.Pages.Add()
        $pg.AutoSize = $false
        $shp = $pg.Drop($m, 4, 4)
        $w = $shp.Cells("Width").ResultIU; $h = $shp.Cells("Height").ResultIU
        $ang = $shp.Cells("Angle").ResultIU
        $shp.Cells("Angle").FormulaU = "0 deg"   # pins are in the unrotated local frame (res is stored at -90)
        $pg.PageSheet.Cells("PageWidth").FormulaU = "$($w + 1) in"
        $pg.PageSheet.Cells("PageHeight").FormulaU = "$($h + 1) in"
        $shp.Cells("PinX").FormulaU = "$($shp.Cells('LocPinX').ResultIU + 0.5) in"
        $shp.Cells("PinY").FormulaU = "$($shp.Cells('LocPinY').ResultIU + 0.5) in"
        $f = Join-Path $OutDir ("m{0:d3}.svg" -f $meta.Count)
        $pg.Export($f)
        $meta += [PSCustomObject]@{ name = $m.NameU; file = (Split-Path $f -Leaf); w = $w; h = $h; angle = $ang }
    }
    $meta | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $OutDir "masters.json") -Encoding utf8
    "exported $($meta.Count) masters"
} finally {
    $r = Close-VisioSession -Session $s -Documents @($doc, $st)
    "cleanup: $($r | ConvertTo-Json -Compress)"
}
