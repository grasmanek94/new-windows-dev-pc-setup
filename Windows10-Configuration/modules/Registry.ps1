function Convert-RegistryValue {
    param($State)
    switch ($State.Type) {
        'DWord' { [int32]$State.Value }
        'QWord' { [int64]$State.Value }
        'Binary' { return ,([byte[]]$State.Value) }
        'MultiString' { return ,([string[]]$State.Value) }
        'String' { [string]$State.Value }
        'ExpandString' { [string]$State.Value }
        default { throw "Registry type $($State.Type) cannot be restored." }
    }
}

function Set-RegistryState {
    param([string]$Hive, [string]$Key, [string]$Name, $State)
    $root = switch ($Hive) {
        'HKLM' { [Microsoft.Win32.Registry]::LocalMachine }
        'HKCU' { [Microsoft.Win32.Registry]::CurrentUser }
        'HKU' { [Microsoft.Win32.Registry]::Users }
        default { throw 'Unsupported registry hive.' }
    }
    $handle = if ($State.Exists) { $root.CreateSubKey($Key) } else { $root.OpenSubKey($Key, $true) }
    if ($null -eq $handle) { return }
    try {
        if ($State.Exists) {
            $handle.SetValue($Name, (Convert-RegistryValue $State), [Microsoft.Win32.RegistryValueKind]$State.Type)
        } else { $handle.DeleteValue($Name, $false) }
    } finally { $handle.Dispose() }
}

function Get-ManifestRegistryPath {
    param($Item)
    if ($Item.Hive -eq 'HKU') { return "Registry::HKEY_USERS\$($Item.Key)" }
    "$($Item.Hive):\$($Item.Key)"
}
