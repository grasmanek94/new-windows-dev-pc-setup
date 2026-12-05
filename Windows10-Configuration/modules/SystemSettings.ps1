function Get-ServiceStartupState {
    param([string]$Name)
    if (!(Get-Service -Name $Name -ErrorAction SilentlyContinue)) { return [pscustomobject]@{ Exists = $false } }
    $path = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
    $start = Get-RegistryState $path 'Start'
    $delayed = Get-RegistryState $path 'DelayedAutostart'
    if (!$start.Exists -or $start.Value -notin 2,3,4) { return [pscustomobject]@{ Exists = $false } }
    $mode = switch ($start.Value) {
        2 { if ($delayed.Value -eq 1) { 'delayed-auto' } else { 'auto' } }
        3 { 'demand' }
        4 { 'disabled' }
    }
    [pscustomobject]@{ Exists = $true; Value = $mode }
}

function Get-TaskObject {
    param([string]$Path)
    $scheduler = New-Object -ComObject 'Schedule.Service'
    $scheduler.Connect()
    $split = $Path.LastIndexOf('\')
    try { $scheduler.GetFolder($Path.Substring(0,$split)).GetTask($Path.Substring($split + 1)) }
    catch {
        $cause = $_.Exception
        while ($cause.InnerException) { $cause = $cause.InnerException }
        if ($cause.HResult -notin -2147024894,-2147024893) { throw }
    }
}

function Get-HibernationState {
    $path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Power'
    $enabled = Get-RegistryState $path 'HibernateEnabled'
    $enabledValue = if ($enabled.Exists) { [bool]$enabled.Value } else {
        # A fresh Windows installation can use hibernation without an explicit registry value.
        Initialize-PowerApi
        [ConfigurationRestore.PowerApi]::HasHibernationFile()
    }
    $kind = Get-RegistryState $path 'HiberFileType'
    $size = Get-RegistryState $path 'HiberFileSizePercent'
    [pscustomobject]@{ Exists = $true; Value = $enabledValue; FileType = $kind.Value; Percent = $size.Value }
}

function Set-HibernationState {
    param($State)
    if (!$State.Value) { [void](Invoke-WindowsNative powercfg @('/hibernate','off')); return }
    [void](Invoke-WindowsNative powercfg @('/hibernate','on'))
    if ($State.FileType -eq 1) {
        [void](Invoke-WindowsNative powercfg @('/hibernate','/size','0'))
        [void](Invoke-WindowsNative powercfg @('/hibernate','/type','reduced'))
    } elseif ($State.FileType -eq 2) {
        [void](Invoke-WindowsNative powercfg @('/hibernate','/type','full'))
        if ($State.Percent -gt 0) {
            [void](Invoke-WindowsNative powercfg @('/hibernate','/size',[string]$State.Percent))
        }
    }
}

function Get-SystemAuditState {
    param([string]$Name)
    $row = Invoke-WindowsNative auditpol @('/get',"/subcategory:$Name",'/r') | ConvertFrom-Csv
    if ($row.'Setting Value' -match '^[0-3]$') {
        return [pscustomobject]@{ Exists = $true; Value = [int]$row.'Setting Value' }
    }
    $value = switch ($row.'Inclusion Setting') {
        'No Auditing' { 0 }; 'Success' { 1 }; 'Failure' { 2 }; 'Success and Failure' { 3 }
    }
    if ($null -eq $value) { return [pscustomobject]@{ Exists = $false } }
    [pscustomobject]@{ Exists = $true; Value = $value }
}

function Set-SystemAuditState {
    param([string]$Name, [int]$Value)
    $success = if ($Value -band 1) { 'enable' } else { 'disable' }
    $failure = if ($Value -band 2) { 'enable' } else { 'disable' }
    [void](Invoke-WindowsNative auditpol @('/set',"/subcategory:$Name","/success:$success","/failure:$failure"))
}

function Get-FirewallNotificationState {
    param([string]$Profile, [switch]$Effective)
    $store = if ($Effective) { 'ActiveStore' } else { 'PersistentStore' }
    $value = (Get-NetFirewallProfile -Name $Profile -PolicyStore $store -ErrorAction Stop).NotifyOnListen
    switch ([string]$value) {
        { $_ -in 'True','1' } { [pscustomobject]@{ Exists = $true; Value = $true } }
        { $_ -in 'False','0' } { [pscustomobject]@{ Exists = $true; Value = $false } }
        default { [pscustomobject]@{ Exists = $false; Detail = 'The firewall notification preference has no explicit Boolean value.' } }
    }
}

function Get-LanguageListState {
    $list = @(foreach ($entry in (Get-WinUserLanguageList)) {
        [pscustomobject][ordered]@{
            LanguageTag = [string]$entry.LanguageTag
            InputMethodTips = @($entry.InputMethodTips)
            Handwriting = [bool]$entry.Handwriting
            Spellchecking = [bool]$entry.Spellchecking
        }
    })
    [pscustomobject]@{ Exists = [bool]$list.Count; Value = $list }
}

function Set-LanguageListState {
    param($State)
    if (!$State.Value.Count) { throw 'At least one user language is required.' }
    $list = New-WinUserLanguageList -Language $State.Value[0].LanguageTag
    foreach ($entry in @($State.Value | Select-Object -Skip 1)) { [void]$list.Add($entry.LanguageTag) }
    for ($i = 0; $i -lt $list.Count; $i++) {
        $list[$i].InputMethodTips.Clear()
        foreach ($tip in $State.Value[$i].InputMethodTips) { [void]$list[$i].InputMethodTips.Add($tip) }
        $list[$i].Handwriting = [bool]$State.Value[$i].Handwriting
        $list[$i].Spellchecking = [bool]$State.Value[$i].Spellchecking
    }
    Set-WinUserLanguageList -LanguageList $list -Force -ErrorAction Stop
}
