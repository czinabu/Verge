# Rebuild the gear-finish .ptex graphs from src/ and export them with Material Maker for Godot 4,
# then copy the maps into ../../assets/textures/gear/<finish>/ as Color.png, NormalGL.png and ORM.png.
# Usage: pwsh -File tools\materials\export_all.ps1 [-Size 1024] [-Only armor_plate,rubber] [-MaterialMaker <exe>]
# Material Maker needs the startup-crash fix in mm_fix/ installed next to its exe (see README.md).
param(
    [string]$MaterialMaker = 'C:\Users\caleb\AresAssets\tools\material_maker\material_maker.exe',
    [int]$Size = 1024,
    [string[]]$Only = @()
)
$ErrorActionPreference = 'Stop'
# pwsh -File passes "a,b" as one string: split it so -Only works from the command line too.
$Only = @($Only | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$here = $PSScriptRoot
if (-not (Test-Path $MaterialMaker)) { throw "Material Maker not found at $MaterialMaker (pass -MaterialMaker)" }
$mmExe = (Resolve-Path $MaterialMaker).Path -replace '\\', '/'
$gear = Join-Path $here '..\..\assets\textures\gear'
# Material Maker writes <graph>_albedo.png, _normal.png, _orm.png (and a .tres) into a scratch folder first.
$tmp = Join-Path ([IO.Path]::GetTempPath()) 'ares_mm_export'
New-Item -ItemType Directory -Force $tmp | Out-Null
$out = (Resolve-Path $tmp).Path -replace '\\', '/'

python -I (Join-Path $here 'build_ptex.py')
if ($LASTEXITCODE) { throw "build_ptex.py failed" }

# graph name -> finish folder used by core/visual/gear_shapes.gd
$finishes = [ordered]@{ armor_plate = 'plate'; fabric_weave = 'fabric'; webbing = 'webbing'; rubber = 'rubber'; gunmetal = 'gunmetal'; polymer = 'polymer'; carpaint = 'carpaint'; rustpaint = 'rustpaint' }
$mats = @($finishes.Keys)
if ($Only.Count) { $mats = $mats | Where-Object { $Only -contains $_ } }
$failed = @()
foreach ($m in $mats) {
    $log = Join-Path $tmp "mm_export_$m.txt"
    $ptex = (Resolve-Path (Join-Path $here "$m.ptex")).Path -replace '\\', '/'
    $sw = [Diagnostics.Stopwatch]::StartNew()
    # Material Maker's CLI export: forward-slash paths, target must be quoted (it has a space).
    $p = Start-Process $mmExe -ArgumentList @(
        '--export-material', '--target', '"Godot/Godot 4 Standard"', '--size', "$Size",
        '-o', $out, $ptex) -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -NoNewWindow
    if (-not $p.WaitForExit(300000)) { $p.Kill(); $failed += $m; Write-Host "$m TIMEOUT"; continue }
    $ok = Select-String -Path $log -Pattern 'succesfully exported' -Quiet
    Write-Host ("{0,-13} exit {1} in {2:N1}s {3}" -f $m, $p.ExitCode, $sw.Elapsed.TotalSeconds, $(if ($ok) { 'OK' } else { 'FAILED' }))
    if (-not $ok) { $failed += $m; Get-Content $log | Select-String -Pattern 'ERROR|error|SHADER|line' | Select-Object -First 30; continue }
    $dst = Join-Path $gear $finishes[$m]
    New-Item -ItemType Directory -Force $dst | Out-Null
    Copy-Item (Join-Path $tmp "${m}_albedo.png") (Join-Path $dst 'Color.png') -Force
    Copy-Item (Join-Path $tmp "${m}_normal.png") (Join-Path $dst 'NormalGL.png') -Force
    Copy-Item (Join-Path $tmp "${m}_orm.png") (Join-Path $dst 'ORM.png') -Force
    Write-Host "  -> $((Resolve-Path $dst).Path)"
}
if ($failed.Count) { throw "Export failed: $($failed -join ', ')" }
