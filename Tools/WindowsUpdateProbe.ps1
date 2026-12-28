# Only for a fresh, disposable Windows runner after publishing a signed feed.
param([ValidateSet('probe', 'published')][string]$Mode = 'probe')
$fromPublished = $Mode -eq 'published'
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or (Get-Process Caldas -ErrorAction SilentlyContinue)) {
    throw "Use an empty runner for the release check."
}
$dir = New-Item -ItemType Directory (Join-Path $env:RUNNER_TEMP 'Caldas upgrade probe')
$record = (Get-Content updates\windows.txt -Raw).Trim().Split(' ')
$target = $record[1]
$arch = $env:PROCESSOR_ARCHITECTURE.ToLowerInvariant()
if ($arch -eq 'AMD64') { $arch = 'x64' }
if ($fromPublished) {
    # Use the first shipped updater, with the ZIP hashes from its signed release record.
    $hashes = @{
        x64 = '6a5da4dd53dfce0139a31f459f1ab7bdb443ea21853016f2fc1a2fe3b8c72093'
        arm64 = 'e96247bd6b15f1afdf15a0ff2d71647ef3299f50ec76807db513924746fe92d7'
    }
    $zip = Join-Path $env:RUNNER_TEMP 'Caldas-2.1.0.zip'
    $base = 'https://github.com/whoElseButUmar/the-caldas-experience/releases/download/windows-v2.1.0'
    Invoke-WebRequest "$base/The-Caldas-Experience-$arch.zip" -OutFile $zip -MaximumRetryCount 2
    if ((Get-FileHash $zip).Hash -ne $hashes[$arch]) { throw 'Unexpected 2.1.0 package' }
    Expand-Archive $zip -DestinationPath $dir
    Set-Location $dir
    if ((Get-Item Caldas.exe).VersionInfo.FileVersion -ne '2.1.0') { throw 'Wrong starting version' }
} else {
    $compiler = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
    if (!(Test-Path $compiler)) { $compiler = "$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe" }
    & $compiler /nologo /optimize+ /platform:anycpu /codepage:65001 /r:System.IO.Compression.dll /r:System.Windows.Forms.dll /r:System.Drawing.dll /target:winexe "/out:$dir\Check.exe" Windows\Update.cs
    if ($LASTEXITCODE) { throw "Helper build failed" }
    $rc = Get-Content Windows\App.rc -Raw
    $version = $rc.Substring($rc.IndexOf('1 VERSIONINFO'))
    $version = $version -replace '(FILEVERSION|PRODUCTVERSION) [0-9,]+','$1 0,0,1,0'
    $version = $version -replace '"[0-9]+\.[0-9]+\.[0-9]+\\0"', '"0.0.1\0"'
    $source = Resolve-Path Tools\WindowsUpdateProbe.cpp
    $vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -property installationPath
    Set-Location $dir
    "#include <windows.h>`r`n110 RCDATA `"Check.exe`"`r`n$version" | Set-Content -Encoding Ascii Probe.rc
    & cmd /c "`"$vs\Common7\Tools\VsDevCmd.bat`" -arch=$arch -host_arch=$arch && rc /nologo Probe.rc && cl /nologo /std:c++17 /utf-8 /EHsc /DUNICODE /D_UNICODE /FeCaldas.exe `"$source`" Probe.res user32.lib advapi32.lib ole32.lib"
    if ($LASTEXITCODE) { throw 'Probe build failed' }
}
$settings = New-Item -Path 'HKCU:\Software\The Caldas Experience' -Force
New-ItemProperty $settings.PSPath -Name Size -Value 2 -PropertyType DWord | Out-Null
if ($fromPublished) {
    New-ItemProperty $settings.PSPath -Name AutomaticUpdates -Value 1 -PropertyType DWord | Out-Null
}
Set-Content unrelated.txt 'keep'
$old = Start-Process .\Caldas.exe -PassThru
if (!$old.WaitForExit(190000)) { throw "Update timed out" }
if ($old.ExitCode) { throw "The updater didn't complete ($($old.ExitCode))" }
for ($n = 0; $n -lt 60; $n++) {
    $app = Get-Process Caldas -ErrorAction SilentlyContinue
    if ($app -and !(Get-ChildItem -Force -Directory .caldas-*)) { break }
    Start-Sleep 1
}
if (@($app).Count -ne 1 -or !$app -or $app.Path -ne "$dir\Caldas.exe" -or $app.HasExited) { throw 'Restart failed' }
$installed = (Get-Item Caldas.exe).VersionInfo
if ($installed.FileVersion -ne $target -or $installed.FileVersionRaw.ToString() -ne "$target.0") {
    throw "Expected $target but found $($installed.FileVersion) / $($installed.FileVersionRaw)"
}
if ((Get-ItemProperty $settings.PSPath).Size -ne 2 -or (Get-Content unrelated.txt) -ne 'keep') { throw 'Settings or files changed' }
if (Get-ChildItem -Force -Directory .caldas-*) { throw 'Update folder left behind' }
if ($fromPublished -and (Get-ItemProperty $settings.PSPath).AutomaticUpdates -ne 1) {
    throw 'Update preference changed'
}
Write-Output "Updated in place to $target on $arch. The app restarted and kept the settings."
Stop-Process -Id $app.Id
