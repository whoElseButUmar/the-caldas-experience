$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$out = '..\.build\windows'
New-Item -ItemType Directory -Force $out | Out-Null
python shaders.py
if ($LASTEXITCODE) { throw 'Shader translation failed' }
$fxc = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\fxc.exe" | Sort-Object FullName | Select-Object -Last 1
$failed = $false
foreach ($s in 'Cat:skin:vs','Cat:hair:vs','Cat:shade:ps','Cat:floorVertex:vs','Cat:shadow:ps','Duck:vs:vs','Duck:ps:ps','Fish:vs:vs','Fish:ps:ps') {
    $name,$entry,$stage = $s.Split(':')
    & $fxc.FullName /nologo /O3 /T "${stage}_5_0" /E $entry /Fo "$out\$name-$entry.cso" "$out\$name.hlsl"
    if ($LASTEXITCODE) { $failed = $true }
}
swiftc --version
$files = (Get-Content Sources.txt -Raw).Trim().Split(' ') | ForEach-Object { "..\Sources\Caldas\$_.swift" }
$files += Get-ChildItem *.swift -Exclude Render.swift | ForEach-Object { $_.FullName }
swiftc -D WINDOWS_PORT -parse-as-library -O -whole-module-optimization -emit-library -module-name CaldasEngine @files -o "$out\CaldasEngine.dll"
if ($LASTEXITCODE) { throw 'Swift engine build failed' }
Get-ChildItem $out
dumpbin /exports "$out\CaldasEngine.dll" | Select-String 'pet_'
dumpbin /dependents "$out\CaldasEngine.dll"
swiftc -print-target-info
if ($failed) { throw 'Shader compilation failed' }
