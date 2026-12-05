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
        if ([IO.File]::Exists($path)) { [IO.File]::Replace($temporary, $path, $null) }
        else { [IO.File]::Move($temporary, $path) }
    } finally { [IO.File]::Delete($temporary) }
}
