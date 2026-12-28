# Run on a clean Windows runner with no other copy open.
param([Parameter(Mandatory)][string] $App)
$ErrorActionPreference = 'Stop'
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class CaldasCheck {
    [DllImport("user32.dll", CharSet=CharSet.Unicode)]
    public static extern IntPtr FindWindow(string name, string title);
    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr window, out uint pid);
    [DllImport("user32.dll")]
    public static extern bool PostMessage(IntPtr window, uint msg, IntPtr w, IntPtr l);
}
'@
function Get-PetWindow($process) {
    $window = [CaldasCheck]::FindWindow('Caldas.DesktopPets.Main','The Caldas Experience')
    [uint32] $owner = 0
    [void][CaldasCheck]::GetWindowThreadProcessId($window,[ref] $owner)
    if (!$window -or $process.HasExited -or $owner -ne $process.Id) {
        throw 'The pets did not stay open in the original process.'
    }
    return $window
}

$first = Start-Process $App -PassThru
try {
    Start-Sleep -Seconds 4
    $window = Get-PetWindow $first
    $second = Start-Process $App -PassThru
    if (!$second.WaitForExit(5000) -or $second.ExitCode -ne 0) {
        throw 'A second launch did not return control to the original process.'
    }
    Start-Sleep -Milliseconds 700
    $window = Get-PetWindow $first
    [void][CaldasCheck]::PostMessage($window,0x1f,0,0) # WM_CANCELMODE
    Start-Sleep -Milliseconds 500
    [void][CaldasCheck]::PostMessage($window,0x10,0,0) # WM_CLOSE
    if (!$first.WaitForExit(5000) -or $first.ExitCode -ne 0) { throw 'The app did not exit cleanly.' }
} finally {
    if (!$first.HasExited) { $first.Kill() }
    if ($second -and !$second.HasExited) { $second.Kill() }
}
