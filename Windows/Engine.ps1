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
$runtime = (swiftc -print-target-info | ConvertFrom-Json).paths.runtimeLibraryPaths[0]
$vc = Get-ChildItem "$env:VCToolsRedistDir\$env:VSCMD_ARG_TGT_ARCH\Microsoft.VC*.CRT" -Directory | Select-Object -Last 1
$dirs = @($runtime, $vc.FullName)
$needed = [Collections.Generic.Queue[string]]::new()
$needed.Enqueue("CaldasEngine.dll")
while ($needed.Count) {
    $binary = $needed.Dequeue()
    $imports = dumpbin /dependents "$out\$binary"
    foreach ($line in $imports) {
        $name = $line.Trim()
        if ($name -notmatch '^[A-Za-z0-9._-]+\.dll$' -or (Test-Path "$out\$name")) { continue }
        foreach ($dir in $dirs) {
            if ($dir -and (Test-Path "$dir\$name")) {
                Copy-Item "$dir\$name" -Destination $out
                $needed.Enqueue($name)
                break
            }
        }
    }
}
Get-ChildItem "$out\*.dll" | Select-Object Name, Length | Format-Table
