param([Parameter(Mandatory)][ValidateSet("x64","arm64")][string]$Arch)
$ErrorActionPreference = 'Stop'
$folder = Join-Path $env:LOCALAPPDATA 'Programs\The Caldas Experience'
if ($env:GITHUB_ACTIONS -ne 'true' -or (Test-Path $folder)) { throw 'Use a fresh Windows runner.' }
$exe = "installers\The-Caldas-Experience-Setup-$Arch.exe"
Expand-Archive "packages\The-Caldas-Experience-$Arch.zip" .build\reference
# This test captures only the installer window in the disposable CI desktop.
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class Wizard {
    [StructLayout(LayoutKind.Sequential)]
    public struct Rect { public int Left,Top,Right,Bottom; }
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] private static extern IntPtr FindWindow(string c,string title);
    public static IntPtr Welcome() {
        var w = FindWindow("TWizardForm", null);
        Rect rect;
        return w != IntPtr.Zero && IsWindowVisible(w) && GetWindowRect(w, out rect)
            && rect.Right > rect.Left && rect.Bottom > rect.Top ? w : IntPtr.Zero;
    }
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr w);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr w,out Rect rect);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr w,IntPtr dc,uint flags);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr w,uint id,IntPtr first,IntPtr second);
}
'@
$intro = Start-Process $exe -PassThru
for ($n = 0; $n -lt 100; $n++) {
    $window = [Wizard]::Welcome()
    if ($window -ne [IntPtr]::Zero) { break }
    if ($intro.HasExited) { throw "Installer exited early ($($intro.ExitCode))" }
    Start-Sleep -Milliseconds 150
}
if ($window -eq [IntPtr]::Zero) { throw 'Welcome window did not open.' }
Start-Sleep -Milliseconds 600
$rect = [Wizard+Rect]::new()
if (![Wizard]::GetWindowRect($window,[ref]$rect)) { throw 'Could not measure the welcome window.' }
Write-Host "Welcome window size $($rect.Right-$rect.Left) x $($rect.Bottom-$rect.Top)"
$bmp = [Drawing.Bitmap]::new(($rect.Right-$rect.Left),($rect.Bottom-$rect.Top))
$gfx = [Drawing.Graphics]::FromImage($bmp)
$dc = $gfx.GetHdc()
try { if (![Wizard]::PrintWindow($window,$dc,2)) { throw 'Could not capture the installer.' } }
finally { $gfx.ReleaseHdc($dc); $gfx.Dispose() }
$bmp.Save((Join-Path $PWD 'welcome.png'),[Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
[void][Wizard]::PostMessage($window,0x10,0,0)
if (!$intro.WaitForExit(15000) -or $intro.ExitCode -ne 2 -or (Test-Path "$folder\Caldas.exe")) { throw "Welcome cancellation failed (exited $($intro.HasExited), code $($intro.ExitCode))" }
$setup = Start-Process $exe -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -PassThru -Wait
if ($setup.ExitCode) { throw "Installation failed ($($setup.ExitCode))" }
foreach ($item in Get-ChildItem .build\reference -File -Recurse) {
    $relative = [IO.Path]::GetRelativePath((Resolve-Path .build\reference).Path,$item.FullName)
    if ((Get-FileHash "$folder\$relative").Hash -ne (Get-FileHash $item.FullName).Hash) { throw "Mismatch in $relative" }
}
./Windows/LaunchCheck.ps1 -App "$folder\Caldas.exe"
if (Get-ChildItem "$folder\.caldas-*" -Force) { throw 'Unexpected update check' }
Set-Content "$folder\unrelated.txt" 'keep'
$remove = Start-Process "$folder\unins000.exe" -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -PassThru -Wait
if ($remove.ExitCode -or (Test-Path "$folder\Caldas.exe") -or (Get-Content "$folder\unrelated.txt") -ne 'keep') { throw 'Uninstall failed' }
