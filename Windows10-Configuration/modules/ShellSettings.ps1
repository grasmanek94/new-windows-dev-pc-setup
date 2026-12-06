function Get-ManagedShellLayoutPath {
    Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) 'Windows10-Configuration\ShellLayout.xml'
}

function Get-ManagedShellLayoutState {
    $path = Get-ManagedShellLayoutPath
    if (![IO.File]::Exists($path)) { return [pscustomobject]@{ Exists = $false } }
    [pscustomobject]@{ Exists = $true; Value = [IO.File]::ReadAllText($path) }
}

function Set-ManagedShellLayoutState {
    param($State)
    $path = Get-ManagedShellLayoutPath
    if (!$State.Exists) {
        [IO.File]::Delete($path)
        return
    }
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $path))
    $temporary = "$path.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        [IO.File]::WriteAllText($temporary, [string]$State.Value, (New-Object Text.UTF8Encoding($false)))
        if ([IO.File]::Exists($path)) { [IO.File]::Replace($temporary, $path, [NullString]::Value) }
        else { [IO.File]::Move($temporary, $path) }
    } finally { [IO.File]::Delete($temporary) }
}
function Get-ActiveNumLock {
    if (![Environment]::UserInteractive -or [Diagnostics.Process]::GetCurrentProcess().SessionId -eq 0) { return }
    if (!('ConfigurationRestore.KeyboardIndicators' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace ConfigurationRestore {
    public static class KeyboardIndicators {
        [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] private static extern bool GetKeyboardState([Out] byte[] state);
        [DllImport("user32.dll")] private static extern void keybd_event(byte key, byte scan, uint flags, UIntPtr extra);

        public static bool? ReadNumLock() {
            if (GetForegroundWindow() == IntPtr.Zero) return null;
            byte[] state = new byte[256];
            if (!GetKeyboardState(state)) return null;
            return (state[0x90] & 1) != 0;
        }

        public static void SetNumLock(bool enabled) {
            bool? current = ReadNumLock();
            if (!current.HasValue || current.Value == enabled) return;
            keybd_event(0x90, 0x45, 1, UIntPtr.Zero);
            keybd_event(0x90, 0x45, 3, UIntPtr.Zero);
        }
    }
}
'@
    }
    [ConfigurationRestore.KeyboardIndicators]::ReadNumLock()
}

function Set-ActiveNumLock {
    param([bool]$Enabled)
    if ($null -eq (Get-ActiveNumLock)) { return }
    [ConfigurationRestore.KeyboardIndicators]::SetNumLock($Enabled)
    for ($attempt = 0; $attempt -lt 10; $attempt++) {
        if ((Get-ActiveNumLock) -eq $Enabled) { return }
        Start-Sleep -Milliseconds 50
    }
}
function Test-LocalInboxWallpaper {
    param($State)
    if (!$State.Exists -or $State.Type -ne 'String' -or !$State.Value) { return $false }
    try {
        $path = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($State.Value))
    } catch { return $false }
    $folder = (Join-Path $env:SystemRoot 'Web\Wallpaper') + '\'
    $path.StartsWith($folder, [StringComparison]::OrdinalIgnoreCase) -and
        (Test-Path -LiteralPath $path -PathType Leaf)
}
