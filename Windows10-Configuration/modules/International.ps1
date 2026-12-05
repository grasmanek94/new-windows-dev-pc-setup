$script:InternationalKinds = 'UserInternational','SystemInternational','SignInKeyboard'
$script:UserFormatKey = 'Control Panel\International'
$script:UserInternationalKeys = $script:UserFormatKey,'Keyboard Layout\Preload','Keyboard Layout\Substitutes','Keyboard Layout\Toggle'
$script:SignInKeyboardKey = '.DEFAULT\Keyboard Layout'
$script:CodePageKey = 'SYSTEM\CurrentControlSet\Control\Nls\CodePage'

function Assert-InternationalManifestEntry {
    param($Item)
    $value = $Item.Desired.Value
    if ($Item.Kind -eq 'UserInternational') {
        if ($Item.Scope -ne 'CurrentUser' -or !$value.Languages -or $value.RegionGeoId -le 0 -or
            $value.Culture -notmatch '^[a-z]{2,3}(?:-[a-z0-9]{2,8})+$' -or
            $Item.ExpectedDisplayLanguage -notmatch '^[a-z]{2,3}(?:-[a-z0-9]{2,8})+$' -or !$value.Formats) {
            throw "Invalid profile international settings ($($Item.Id))."
        }
        foreach ($format in $value.Formats.PSObject.Properties) {
            if ($format.Name -notmatch '^[si][a-zA-Z0-9]+$' -or $format.Value -isnot [string]) {
                throw "Invalid regional format value ($($Item.Id))."
            }
        }
    } elseif ($Item.Scope -ne 'Machine' -or !$Item.Admin) {
        throw "Machine international settings require an administrator ($($Item.Id))."
    }
    if ($Item.Kind -eq 'SystemInternational') {
        if ($value.Locale -notmatch '^[a-z]{2,3}(?:-[a-z0-9]{2,8})+$' -or
            @($value.CodePages.ACP,$value.CodePages.OEMCP,$value.CodePages.MACCP |
                Where-Object { $_ -is [string] -and $_ -eq '65001' }).Count -ne 3) {
            throw "Invalid system locale or UTF-8 code pages ($($Item.Id))."
        }
    }
    if ($Item.Kind -eq 'SignInKeyboard') {
        if (!$value.Preload) { throw 'At least one sign-in keyboard layout is required.' }
        foreach ($name in 'Preload','Substitutes') {
            $seen = @{}
            $namePattern = if ($name -eq 'Preload') { '^[1-9][0-9]*$' } else { '^[0-9a-f]{8}$' }
            foreach ($entry in $value.$name) {
                if ($entry.Name -notmatch $namePattern -or $entry.Value -notmatch '^[0-9a-f]{8}$' -or
                    $entry.Type -ne 'String' -or !$entry.Exists -or $seen.ContainsKey($entry.Name)) {
                    throw "Invalid sign-in keyboard mapping ($($Item.Id))."
                }
                $seen[$entry.Name] = $true
            }
        }
    }
    foreach ($id in $Item.RequiredKeyboardLayouts) {
        if ($id -notmatch '^[0-9a-f]{8}$') { throw "Invalid Windows keyboard layout identifier ($($Item.Id))." }
    }
}

function Get-InternationalRegistryValues {
    param([string]$Path)
    if (!(Test-Path -LiteralPath $Path)) { return }
    $key = Get-Item -LiteralPath $Path -ErrorAction Stop
    try { $names = @($key.GetValueNames() | Sort-Object) }
    finally { $key.Dispose() }
    foreach ($name in $names) {
        $state = Get-RegistryState $Path $name
        if ($state.Exists) {
            [pscustomobject][ordered]@{ Name = $name; Exists = $true; Type = $state.Type; Value = $state.Value }
        }
    }
}

function Restore-InternationalRegistryValues {
    param([string]$Hive, [string]$Key, [string]$Path, $Values)
    $names = @($Values | ForEach-Object Name)
    foreach ($state in $Values) { Set-RegistryState $Hive $Key $state.Name $state }
    foreach ($state in (Get-InternationalRegistryValues $Path)) {
        if ($state.Name -notin $names) {
            Set-RegistryState $Hive $Key $state.Name ([pscustomobject]@{ Exists = $false })
        }
    }
}

function Get-InternationalSettingState {
    param($Item)
    switch ($Item.Kind) {
        'UserInternational' {
            $backup = [ordered]@{}
            foreach ($key in $script:UserInternationalKeys) {
                $backup[$key] = @(Get-InternationalRegistryValues "HKCU:\$key")
            }
            $formats = [ordered]@{}
            foreach ($name in $Item.Desired.Value.Formats.PSObject.Properties.Name) {
                $formats[$name] = ($backup[$script:UserFormatKey] | Where-Object Name -EQ $name).Value
            }
            $culture = Get-RegistryState "HKCU:\$script:UserFormatKey" 'LocaleName'
            [pscustomobject]@{
                Exists = $true
                Value = [pscustomobject][ordered]@{
                    Languages = (Get-LanguageListState).Value
                    DisplayLanguageOverride = (Get-WinUILanguageOverride -ErrorAction Stop).Name
                    InputMethodOverride = (Get-WinDefaultInputMethodOverride -ErrorAction Stop).InputMethodTip
                    CultureFromLanguageListOptOut = [bool](Get-WinCultureFromLanguageListOptOut -ErrorAction Stop)
                    Culture = $culture.Value
                    RegionGeoId = (Get-WinHomeLocation -ErrorAction Stop).GeoId
                    Formats = [pscustomobject]$formats
                }
                RegistryBackup = [pscustomobject]$backup
            }
        }
        'SystemInternational' {
            $locale = Get-RegistryState 'HKLM:\SYSTEM\CurrentControlSet\Control\Nls\Language' 'Default'
            if ($locale.Type -ne 'String' -or $locale.Value -notmatch '^[0-9a-f]{4}$') {
                throw 'The target system locale cannot be backed up.'
            }
            $localeName = [Globalization.CultureInfo]::GetCultureInfo([Convert]::ToInt32($locale.Value,16)).Name
            $backup = [ordered]@{}
            $codePages = [ordered]@{}
            foreach ($name in 'ACP','OEMCP','MACCP') {
                $backup[$name] = Get-RegistryState "HKLM:\$script:CodePageKey" $name
                $codePages[$name] = $backup[$name].Value
            }
            [pscustomobject]@{
                Exists = $true
                Value = [pscustomobject][ordered]@{ Locale = $localeName; CodePages = [pscustomobject]$codePages }
                RegistryBackup = [pscustomobject]$backup
            }
        }
        'SignInKeyboard' {
            $path = "Registry::HKEY_USERS\$script:SignInKeyboardKey"
            [pscustomobject]@{
                Exists = $true
                Value = [pscustomobject][ordered]@{
                    Preload = @(Get-InternationalRegistryValues "$path\Preload")
                    Substitutes = @(Get-InternationalRegistryValues "$path\Substitutes")
                }
            }
        }
    }
}

function Write-UserInternationalState {
    param($State, $Current)
    $desired = $State.Value
    $actual = $Current.Value

    # Keep the formats stable while Windows updates the language list and its input methods.
    if (!$actual.CultureFromLanguageListOptOut) {
        Set-WinCultureFromLanguageListOptOut -OptOut $true -ErrorAction Stop
    }
    if ((ConvertTo-Json -InputObject $actual.Languages -Depth 6 -Compress) -cne
        (ConvertTo-Json -InputObject $desired.Languages -Depth 6 -Compress)) {
        Set-LanguageListState ([pscustomobject]@{ Value = $desired.Languages })
    }
    if ((Get-WinUILanguageOverride -ErrorAction Stop).Name -ne $desired.DisplayLanguageOverride) {
        if ($desired.DisplayLanguageOverride) { Set-WinUILanguageOverride -Language $desired.DisplayLanguageOverride -ErrorAction Stop }
        else { Set-WinUILanguageOverride -ErrorAction Stop }
    }
    if ((Get-WinDefaultInputMethodOverride -ErrorAction Stop).InputMethodTip -ne $desired.InputMethodOverride) {
        if ($desired.InputMethodOverride) {
            Set-WinDefaultInputMethodOverride -InputTip $desired.InputMethodOverride -ErrorAction Stop
        } else { Set-WinDefaultInputMethodOverride -ErrorAction Stop }
    }
    if ((Get-RegistryState "HKCU:\$script:UserFormatKey" 'LocaleName').Value -ne $desired.Culture) {
        Set-Culture -CultureInfo $desired.Culture -ErrorAction Stop
    }
    if ((Get-WinHomeLocation -ErrorAction Stop).GeoId -ne $desired.RegionGeoId) {
        Set-WinHomeLocation -GeoId $desired.RegionGeoId -ErrorAction Stop
    }
    if ($State.PSObject.Properties['RegistryBackup']) {
        # A locale change can reset additional format defaults. Restore the complete saved values of these keys.
        foreach ($key in $script:UserInternationalKeys) {
            Restore-InternationalRegistryValues 'HKCU' $key "HKCU:\$key" $State.RegistryBackup.$key
        }
    } else {
        foreach ($format in $desired.Formats.PSObject.Properties) {
            $old = Get-RegistryState "HKCU:\$script:UserFormatKey" $format.Name
            if ($old.Type -ne 'String' -or $old.Value -cne $format.Value) {
                $value = [pscustomobject]@{ Exists = $true; Type = 'String'; Value = $format.Value }
                Set-RegistryState 'HKCU' $script:UserFormatKey $format.Name $value
            }
        }
    }
    if ([bool](Get-WinCultureFromLanguageListOptOut -ErrorAction Stop) -ne $desired.CultureFromLanguageListOptOut) {
        Set-WinCultureFromLanguageListOptOut -OptOut $desired.CultureFromLanguageListOptOut -ErrorAction Stop
    }
}

function Write-InternationalSettingState {
    param($Item, $State, $Current)
    switch ($Item.Kind) {
        'UserInternational' { Write-UserInternationalState $State $Current }
        'SystemInternational' {
            if ($Current.Value.Locale -ne $State.Value.Locale) {
                Set-WinSystemLocale -SystemLocale $State.Value.Locale -ErrorAction Stop
            }
            # Set-WinSystemLocale can reset the code pages, so write these after the locale.
            foreach ($name in 'ACP','OEMCP','MACCP') {
                $value = if ($State.PSObject.Properties['RegistryBackup']) { $State.RegistryBackup.$name }
                    else { [pscustomobject]@{ Exists = $true; Type = 'String'; Value = $State.Value.CodePages.$name } }
                Set-RegistryState 'HKLM' $script:CodePageKey $name $value
            }
        }
        'SignInKeyboard' {
            # Install substitutions before publishing the list that uses them.
            foreach ($name in 'Substitutes','Preload') {
                $key = "$script:SignInKeyboardKey\$name"
                Restore-InternationalRegistryValues 'HKU' $key "Registry::HKEY_USERS\$key" $State.Value.$name
            }
        }
    }
}

function Set-InternationalSettingState {
    param($Item, $State, $Current)
    try {
        Write-InternationalSettingState $Item $State $Current
        $after = Get-InternationalSettingState $Item
        if (!(Test-ConfigurationState $Item $after $State)) {
            throw 'The configured international settings differ after the write.'
        }
    } catch {
        $failure = $_
        try {
            $partial = Get-InternationalSettingState $Item
            Write-InternationalSettingState $Item $Current $partial
            $restored = Get-InternationalSettingState $Item
            if (!(Test-ConfigurationState $Item $restored $Current)) { throw 'The recovery readback differs.' }
        } catch { Write-Warning "Could not restore the partial international change. See the saved journal. $($_.Exception.Message)" }
        throw $failure
    }
}

function Get-InternationalPrerequisite {
    param($Item, $Current)
    if ($Item.Kind -eq 'UserInternational' -and $Item.ExpectedDisplayLanguage -and
        !(Test-Path -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Control\MUI\UILanguages\$($Item.ExpectedDisplayLanguage)")) {
        return "Install the $($Item.ExpectedDisplayLanguage) Windows display language on this target first."
    }
    foreach ($id in $Item.RequiredKeyboardLayouts) {
        $file = Get-RegistryState "HKLM:\SYSTEM\CurrentControlSet\Control\Keyboard Layouts\$id" 'Layout File'
        if ($file.Value -notmatch '^[A-Za-z0-9_.-]+\.dll$' -or
            !(Test-Path -LiteralPath (Join-Path $env:SystemRoot "System32\$($file.Value)") -PathType Leaf)) {
            return "The required Windows keyboard layout $id is unavailable."
        }
    }
    $registryValues = if ($Item.Kind -eq 'SignInKeyboard') { $Current.Value.Preload; $Current.Value.Substitutes }
        else { foreach ($saved in $Current.RegistryBackup.PSObject.Properties) { $saved.Value } }
    if (@($registryValues | Where-Object { $_.Exists -and $_.Type -notin 'String','ExpandString','MultiString','DWord','QWord','Binary' }).Count) {
        return 'The target international registry values contain a type that cannot be backed up and restored.'
    }
}
