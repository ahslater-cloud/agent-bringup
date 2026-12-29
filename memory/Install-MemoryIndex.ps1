# Installs this folder's MEMORY.md (the master index) as Claude Code's memory index on this machine.
# Run once on a new machine, and again after the master changes:
#   powershell -ExecutionPolicy Bypass -File Install-MemoryIndex.ps1 -WorkDir <folder>
# -WorkDir is the folder Claude sessions are opened in (default: two levels up from here).
# -Private is an optional folder of private memories with its own MEMORY.md, installed first when it exists
#          (default: user_specific\memory beside this repo, so it is never inside it).
# -Only    installs just these memory names (e.g. -Only chat-math-no-inline-dollar,schematic-layout-quality).
# -Copy    copies the memory bodies next to the index instead of linking here, so this folder can be deleted.
# Lines already in the index whose name is not in a master (the machine owner's own memories) are kept.
param([string]$WorkDir = (Split-Path (Split-Path $PSScriptRoot)), [string[]]$Only, [switch]$Copy,
      [string]$Private = (Join-Path (Split-Path (Split-Path $PSScriptRoot)) 'user_specific\memory'))

$slug = $WorkDir.TrimEnd('\') -replace '[^A-Za-z0-9]', '-'
$dst = Join-Path $env:USERPROFILE ".claude\projects\$slug\memory"
New-Item -ItemType Directory -Force $dst | Out-Null

$nameOf = { param($l) if ($l -match '^- \[([\w.-]+)\]') { $Matches[1] } }
$dirs = @($Private, $PSScriptRoot) | Where-Object { Test-Path "$_\MEMORY.md" }
$bundle = @(); $sel = @(); $bases = @()
foreach ($d in $dirs) {
    $master = Get-Content "$d\MEMORY.md" -Encoding UTF8
    $bundle += $master | ForEach-Object { & $nameOf $_ }
    $part = $master | Where-Object { -not $Only -or (& $nameOf $_) -in $Only }
    $base = $d -replace '\\', '/'
    $bases += $base
    if ($Copy) {
        $part | Where-Object { $_ -match '\]\(([\w.-]+\.md)\)' } | ForEach-Object { Copy-Item "$d\$($Matches[1])" $dst -Force }
    } else {
        # Relative links in the master -> absolute links to this machine's copy of the memory files
        $part = $part -replace '\]\(([\w.-]+\.md)\)', "](<$base/`$1>)"
    }
    $sel += $part
}

$own = if (Test-Path "$dst\MEMORY.md") {
    # Bundle lines: names in a master, or links into these folders (memories since removed from a master)
    Get-Content "$dst\MEMORY.md" -Encoding UTF8 | Where-Object {
        $l = $_
        (& $nameOf $l) -notin $bundle -and -not ($bases | Where-Object { $l.Contains("](<$_/") }) } }
@($sel) + @($own) | Set-Content "$dst\MEMORY.md" -Encoding UTF8
Write-Output "Installed $dst\MEMORY.md ($(@($sel).Count) bundle + $(@($own).Count) kept lines)"
