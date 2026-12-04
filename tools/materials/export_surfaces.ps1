# Export the world-surface graphs with Material Maker and convert them into the ambientCG-style sets
# that surface.gdshader reads: ../../assets/textures/<Name>/Color.jpg, NormalGL.jpg, Roughness.jpg.
# Usage: pwsh -File tools\materials\export_surfaces.ps1 [-Only concrete_cast] [-MaterialMaker <exe>]
# Needs Material Maker with the startup-crash fix (see README.md), and Python 3 with Pillow and numpy
# for convert_surfaces.py (pass -Python to point at another interpreter).
param(
    [string]$MaterialMaker = 'C:\Users\caleb\AresAssets\tools\material_maker\material_maker.exe',
    [string]$Python = 'python',
    [string[]]$Only = @()
)
$ErrorActionPreference = 'Stop'
$Only = @($Only | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$here = $PSScriptRoot
if (-not (Test-Path $MaterialMaker)) { throw "Material Maker not found at $MaterialMaker (pass -MaterialMaker)" }
$mmExe = (Resolve-Path $MaterialMaker).Path -replace '\\', '/'
$tmp = Join-Path ([IO.Path]::GetTempPath()) 'ares_mm_surfaces'
New-Item -ItemType Directory -Force $tmp | Out-Null
$out = (Resolve-Path $tmp).Path -replace '\\', '/'

python -I (Join-Path $here 'build_ptex.py')
if ($LASTEXITCODE) { throw "build_ptex.py failed" }

# graph -> export size (the set's name and target mean live in convert_surfaces.py)
$sizes = [ordered]@{ concrete_cast = 2048; steel_worn = 1024; glacial_ice = 1024; frost_rock = 1024; river_ice = 1024; thin_ice = 1024; wood_planks = 2048; leather = 1024 }
$mats = @($sizes.Keys)
if ($Only.Count) { $mats = $mats | Where-Object { $Only -contains $_ } }
foreach ($m in $mats) {
    $log = Join-Path $tmp "mm_export_$m.txt"
    $ptex = (Resolve-Path (Join-Path $here "$m.ptex")).Path -replace '\\', '/'
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process $mmExe -ArgumentList @(
        '--export-material', '--target', '"Godot/Godot 4 Standard"', '--size', "$($sizes[$m])",
        '-o', $out, $ptex) -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -NoNewWindow
    if (-not $p.WaitForExit(600000)) { $p.Kill(); throw "$m TIMEOUT" }
    $ok = Select-String -Path $log -Pattern 'succesfully exported' -Quiet
    Write-Host ("{0,-14} exit {1} in {2:N1}s {3}" -f $m, $p.ExitCode, $sw.Elapsed.TotalSeconds, $(if ($ok) { 'OK' } else { 'FAILED' }))
    if (-not $ok) { Get-Content $log | Select-String -Pattern 'ERROR|error|SHADER|line' | Select-Object -First 30; throw "$m export failed" }
    & $Python -I (Join-Path $here 'convert_surfaces.py') $m $tmp (Join-Path $here '..\..\assets\textures')
    if ($LASTEXITCODE) { throw "convert_surfaces.py $m failed" }
}
