foreach ($module in 'Inventory','Registry','GroupPolicy','SystemSettings','International','WindowsComponents','Power','Hardware','ShellSettings') {
    . (Join-Path $PSScriptRoot "$module.ps1")
}

function Import-Configuration {
    param([string]$Path)
    Assert-WindowsPowerShell
    $manifest = Get-Content -LiteralPath $Path -Encoding UTF8 -Raw | ConvertFrom-Json
    if ($manifest.Schema -ne 1 -or !$manifest.Settings -or !$manifest.Source -or !$manifest.Manual) {
        throw 'Invalid configuration manifest.'
    }
    $os = Get-WindowsIdentity
    foreach ($property in 'Edition','Release','Build','Architecture') {
        if ($os.$property -ne $manifest.Source.$property) {
            throw "Incompatible target $property ($($os.$property)). Expected $($manifest.Source.$property)."
        }
    }
    if ($os.Revision -ne $manifest.Source.Revision) {
        Write-Warning "Target patch revision is $($os.Revision); source revision was $($manifest.Source.Revision). Verify component and policy behavior."
    }
    $ids = @{}
    $kinds = @('Registry','GroupPolicy','Service','Task','Feature','Capability','AppDeprovision',
        'AppCurrentUser','InboxOneDrive','PowerIndex','ActivePowerPlan','Hibernation','KeyboardWake','AuditPolicy','FirewallNotification','TimeZone','UserLanguages','ManagedShellLayout') + $script:InternationalKinds
    foreach ($item in $manifest.Settings) {
        if ($item.Id -notmatch '^[a-z0-9._-]{1,140}$' -or $ids.ContainsKey($item.Id) -or
            $item.Kind -notin $kinds -or
            $item.Scope -notin 'Machine','CurrentUser' -or (!$item.Desired.Exists -and
                ($item.Kind -ne 'Registry' -or $item.Desired.Exists -ne $false))) {
            throw "Invalid or duplicate manifest entry ($($item.Id))."
        }
        $ids[$item.Id] = $true
        if ($item.Kind -eq 'Registry' -and ($item.Hive -notin 'HKLM','HKCU','HKU' -or
            ($item.Hive -eq 'HKU' -and $item.Key -notlike '.DEFAULT\*'))) {
            throw "Invalid registry hive or user scope ($($item.Id))."
        }
        if ($item.Kind -eq 'GroupPolicy' -and $item.PolicyScope -notin 'Machine','User') {
            throw "Invalid local policy scope ($($item.Id))."
        }
        if ($item.Kind -eq 'Task' -and $item.Path -notlike '\Microsoft\Windows\*') { throw 'Unexpected task path.' }
        if ($item.AbsenceMatches -and ($item.Kind -ne 'Task' -or $item.Desired.Value -isnot [bool] -or $item.Desired.Value)) {
            throw "Only a disabled scheduled task can match by absence ($($item.Id))."
        }
        if ($item.EnableHyperVManagementParents -and ($item.Kind -ne 'Feature' -or
            $item.Name -ne 'Microsoft-Hyper-V-Management-PowerShell' -or $item.Desired.Value -ne 'Enabled')) {
            throw "Invalid Hyper-V management prerequisite setting ($($item.Id))."
        }
        if ($item.SyncNumLock -and ($item.Kind -ne 'Registry' -or $item.Hive -ne 'HKCU' -or
            $item.Key -ne 'Control Panel\Keyboard' -or $item.Name -ne 'InitialKeyboardIndicators' -or
            $item.Desired.Type -ne 'String' -or $item.Desired.Value -notin '0','2')) {
            throw "Invalid interactive Num Lock setting ($($item.Id))."
        }
        if ($item.ShellFeedPolicyFallback -and ($item.Kind -ne 'Registry' -or $item.Hive -ne 'HKCU' -or
            $item.Key -ne 'Software\Microsoft\Windows\CurrentVersion\Feeds' -or
            $item.Name -ne 'ShellFeedsTaskbarViewMode' -or $item.Desired.Type -ne 'DWord' -or $item.Desired.Value -ne 2)) {
            throw "Invalid taskbar feed policy fallback ($($item.Id))."
        }
        if ($item.MergeOutlookUpdaterBlock -and ($item.Kind -ne 'Registry' -or $item.Hive -ne 'HKLM' -or
            $item.Key -ne 'Software\Microsoft\WindowsUpdate\Orchestrator\UScheduler_Oobe' -or
            $item.Name -ne 'BlockedOobeUpdaters' -or $item.Desired.Type -ne 'String' -or
            $item.Desired.Value -cne '["MS_Outlook"]')) {
            throw "Invalid Outlook updater setting ($($item.Id))."
        }
        if ($item.Kind -eq 'FirewallNotification' -and
            ($item.Name -notin 'Domain','Private','Public' -or $item.Scope -ne 'Machine' -or !$item.Admin -or
            'Security' -notin $item.Risk -or $item.Desired.Value -isnot [bool])) {
            throw "Invalid firewall notification setting ($($item.Id))."
        }
        if ($item.Kind -in 'AppDeprovision','AppCurrentUser' -and
            ($item.Name -notmatch '^(Microsoft\.|MicrosoftWindows\.|windows\.)[a-z0-9._]+$' -or $item.Desired.Value -ne $false)) {
            throw 'Unexpected Appx operation.'
        }
        if ($item.Kind -eq 'InboxOneDrive' -and ($item.Scope -ne 'Machine' -or !$item.Admin -or
            $item.Desired.Value -isnot [bool] -or $item.Desired.Value)) { throw 'Invalid OneDrive removal entry.' }
        if ($item.Kind -in $script:InternationalKinds) { Assert-InternationalManifestEntry $item }
    }
    $manifest
}

function Select-ConfigurationEntry {
    param($Manifest, [string[]]$Include, [string[]]$Skip, [string]$Scope)
    $available = @($Manifest.Settings.Category + $Manifest.Manual.Category | Sort-Object -Unique)
    foreach ($category in @($Include + $Skip)) {
        if ($category -and $category -notin $available) { throw "Unknown category: $category." }
    }
    $Manifest.Settings | Where-Object {
        (!$Include -or $_.Category -in $Include) -and $_.Category -notin $Skip -and
        ($Scope -eq 'All' -or $_.Scope -eq $Scope)
    }
}

function Get-ConfigurationState {
    param($Item)
    switch ($Item.Kind) {
        'Registry' {
            $state = Get-RegistryState (Get-ManifestRegistryPath $Item) $Item.Name
            if ($Item.SyncNumLock) {
                $active = Get-ActiveNumLock
                if ($null -ne $active) { $state | Add-Member -NotePropertyName NumLockActive -NotePropertyValue $active }
            }
            $state
        }
        'ManagedShellLayout' { Get-ManagedShellLayoutState }
        'GroupPolicy' { Get-PolicyState $Item }
        'Service' { Get-ServiceStartupState $Item.Name }
        'Task' {
            $task = Get-TaskObject $Item.Path
            if (!$task) { return [pscustomobject]@{ Exists = $false } }
            [pscustomobject]@{ Exists = $true; Value = [bool]$task.Enabled }
        }
        { $_ -in 'Feature','Capability','AppDeprovision','AppCurrentUser','InboxOneDrive' } { Get-ComponentState $Item }
        'PowerIndex' { Get-PowerIndexState $Item }
        'ActivePowerPlan' {
            $scheme = @(Get-PowerSchemeInventory | Where-Object Active)
            if ($scheme.Count -ne 1) { return [pscustomobject]@{ Exists = $false } }
            [pscustomobject]@{ Exists = $true; Value = $scheme[0].Id }
        }
        'Hibernation' { Get-HibernationState }
        'KeyboardWake' { Get-WakePolicyState }
        'AuditPolicy' { Get-SystemAuditState $Item.Name }
        'FirewallNotification' { Get-FirewallNotificationState $Item.Name }
        'TimeZone' { [pscustomobject]@{ Exists = $true; Value = (Get-TimeZone).Id } }
        'UserLanguages' { Get-LanguageListState }
        { $_ -in $script:InternationalKinds } { Get-InternationalSettingState $Item }
    }
}

function Get-DesiredConfigurationState {
    param($Item, $Current)
    if ($Item.Kind -eq 'KeyboardWake' -and $Item.Desired.Value) { return Get-DesiredWakePolicyState $Current }
    if ($Item.MergeOutlookUpdaterBlock -and $Current.Exists) {
        if ($Current.Type -ne 'String' -or $Current.Value -notmatch '^\s*\[') {
            throw 'The target Windows updater block list is not a JSON string array.'
        }
        $decoded = ConvertFrom-Json -InputObject $Current.Value -ErrorAction Stop
        $blocked = @()
        if ($null -ne $decoded) { $blocked = @($decoded) }
        foreach ($entry in $blocked) {
            if ($entry -isnot [string]) { throw 'The target Windows updater block list contains a non-string value.' }
        }
        if ('MS_Outlook' -cin $blocked) { return $Current }
        $value = ConvertTo-Json -InputObject @($blocked + 'MS_Outlook') -Compress
        return [pscustomobject]@{ Exists = $true; Type = 'String'; Value = $value }
    }
    if ($Item.EnableHyperVManagementParents) {
        return [pscustomobject]@{
            Exists = $true; Value = $Item.Desired.Value
            Parents = @(Get-HyperVManagementParentNames | ForEach-Object { [pscustomobject]@{ Name = $_; Value = 'Enabled' } })
            Companions = @(foreach ($name in (Get-HyperVManagementCompanionNames)) {
                $existing = $Current.Companions | Where-Object Name -EQ $name
                $value = if ($existing.Value -eq 'DisabledWithPayloadRemoved') { $existing.Value } else { 'Disabled' }
                [pscustomobject]@{ Name = $name; Value = $value }
            })
        }
    }
    if ($Item.SyncNumLock -and $Current.PSObject.Properties['NumLockActive']) {
        return [pscustomobject]@{
            Exists = $true; Type = 'String'; Value = $Item.Desired.Value; NumLockActive = ($Item.Desired.Value -eq '2')
        }
    }
    if ($Item.ShellLayoutPath) {
        return [pscustomobject]@{ Exists = $true; Type = 'String'; Value = (Get-ManagedShellLayoutPath) }
    }
    if ($Item.InboxWallpaper) {
        return [pscustomobject]@{ Exists = $true; Type = 'String'
            Value = Join-Path $env:SystemRoot 'Web\Wallpaper\Windows\img0.jpg' }
    }
    if ($Item.Asset -and $Item.Desired.Type -eq 'String') {
        return [pscustomobject]@{ Exists = $true; Type = 'String'
            Value = Join-Path $env:SystemRoot "Media\$($Item.Asset)" }
    }
    $Item.Desired
}

function Test-ConfigurationState {
    param($Item, $Actual, $Expected)
    if ([bool]$Actual.Exists -ne [bool]$Expected.Exists) { return $false }
    if (!$Expected.Exists) { return $true }
    if ($Item.Kind -in 'Registry','GroupPolicy') {
        if ($Actual.Type -ne $Expected.Type -or [bool]$Actual.Delete -ne [bool]$Expected.Delete) { return $false }
        if ($Expected.Delete) { return $true }
    }
    if ($Expected.PSObject.Properties['NumLockActive'] -and $Actual.PSObject.Properties['NumLockActive'] -and
        $Expected.NumLockActive -ne $Actual.NumLockActive) { return $false }
    foreach ($group in 'Parents','Companions') {
        if ($Expected.PSObject.Properties[$group] -and
            (ConvertTo-Json -InputObject $Actual.$group -Compress) -cne
            (ConvertTo-Json -InputObject $Expected.$group -Compress)) { return $false }
    }
    if ($Item.Kind -eq 'KeyboardWake') {
        foreach ($property in 'Armed','Others') {
            if ($Expected.PSObject.Properties[$property] -and
                (@($Actual.$property | Sort-Object) -join "`n") -ne (@($Expected.$property | Sort-Object) -join "`n")) { return $false }
        }
    }
    if ($Item.Kind -in 'AppDeprovision','AppCurrentUser' -and $Expected.PSObject.Properties['Packages']) {
        if ((@($Actual.Packages | Sort-Object) -join "`n") -cne (@($Expected.Packages | Sort-Object) -join "`n")) { return $false }
    }
    if ($Item.Kind -eq 'Hibernation' -and $Expected.Value -and $Expected.PSObject.Properties['FileType']) {
        if ($null -ne $Expected.FileType -and $Actual.FileType -ne $Expected.FileType) { return $false }
        if ($Expected.Percent -gt 0 -and $Actual.Percent -ne $Expected.Percent) { return $false }
    }
    if ($Item.Kind -in $script:InternationalKinds -and $Expected.PSObject.Properties['RegistryBackup']) {
        if ((ConvertTo-Json -InputObject $Actual.RegistryBackup -Depth 12 -Compress) -cne
            (ConvertTo-Json -InputObject $Expected.RegistryBackup -Depth 12 -Compress)) { return $false }
    }
    (ConvertTo-Json -InputObject $Actual.Value -Depth 12 -Compress) -ceq
        (ConvertTo-Json -InputObject $Expected.Value -Depth 12 -Compress)
}

function Get-ConfigurationAlternativeMatch {
    param($Item, $Current)
    if ($Item.AbsenceMatches -and !$Current.Exists) {
        return New-ConfigurationResult $Item 'AbsentAsIntended' 'The optional task is absent, so it cannot run.'
    }
    if ($Item.ShellFeedPolicyFallback -and (!$Current.Exists -or $Current.Type -ne 'DWord' -or $Current.Value -ne 2)) {
        $policy = Get-RegistryState 'HKLM:\Software\Policies\Microsoft\Windows\Windows Feeds' 'EnableFeeds'
        if ($policy.Exists -and $policy.Type -eq 'DWord' -and $policy.Value -eq 0) {
            return New-ConfigurationResult $Item 'MatchesEffectivePolicy' 'The machine policy disables News and interests. The stored per-user mode differs.'
        }
    }
    if ($Item.InboxWallpaper -and (Test-LocalInboxWallpaper $Current) -and
        $Current.Value -ne (Join-Path $env:SystemRoot 'Web\Wallpaper\Windows\img0.jpg')) {
        $mode = Get-RegistryState 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Wallpapers' 'BackgroundType'
        $desktop = Get-RegistryState 'HKCU:\Control Panel\Desktop' 'WallPaper'
        if ($mode.Exists -and $mode.Type -eq 'DWord' -and $mode.Value -eq 0 -and (Test-LocalInboxWallpaper $desktop)) {
            return New-ConfigurationResult $Item 'MatchesLocalWallpaper' 'Picture mode uses a local Windows wallpaper. The stored filename is a different inbox image.'
        }
    }
}

function Get-UnsupportedReason {
    param($Item, $Current, [switch]$ForChange)
    if ($Item.Kind -in $script:InternationalKinds) {
        $reason = Get-InternationalPrerequisite $Item $Current
        if ($reason) { return $reason }
    }
    if ($Item.RequiresCulture) {
        $culture = Get-RegistryState 'HKCU:\Control Panel\International' 'LocaleName'
        if ($culture.Value -ne $Item.RequiresCulture) { return "Set Regional format to $($Item.RequiresCulture) for this profile first." }
    }
    if ($Item.RequiresApp) {
        $name = $Item.RequiresApp.Substring(0,$Item.RequiresApp.LastIndexOf('_'))
        if (!(Get-AppxPackage -Name $name -ErrorAction Stop | Where-Object Name -EQ $name)) {
            return 'The target Windows app is absent from this profile.'
        }
    }
    if ($ForChange -and $Item.Kind -eq 'Registry' -and $Item.Hive -eq 'HKLM' -and
        $Item.Name -eq 'NoConnectedUser' -and $Item.Desired.Value -eq 3 -and $Current.Value -ne 3) {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        try {
            $local = Get-LocalUser -SID $identity.User -ErrorAction SilentlyContinue
            if (!(Test-Administrator) -or !$local -or $local.PrincipalSource -ne 'Local' -or !$local.Enabled) {
                return 'Run from a confirmed, enabled local administrator account before blocking Microsoft account sign-in.'
            }
        } finally { $identity.Dispose() }
    }
    if ($Item.Kind -eq 'Registry' -and $Item.Asset) {
        $file = Join-Path $env:SystemRoot "Media\$($Item.Asset)"
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) { return 'The named inbox sound is missing.' }
    }
    if ($Item.Kind -eq 'ActivePowerPlan') {
        if ($Item.TargetLimitation) { return $Item.TargetLimitation }
        if (!(Get-PowerSchemeInventory | Where-Object Id -EQ $Item.Desired.Value)) {
            return 'The requested power plan is absent on the target.'
        }
    }
    if ($Item.Kind -eq 'KeyboardWake' -and $Current.Detail) { return $Current.Detail }
    if ($Item.InboxWallpaper -and !(Test-Path -LiteralPath (Join-Path $env:SystemRoot 'Web\Wallpaper\Windows\img0.jpg') -PathType Leaf)) {
        return 'The target Windows wallpaper asset is unavailable.'
    }
    if (!$Current.Exists -and $Item.Kind -notin 'Registry','GroupPolicy','ManagedShellLayout') {
        if ($Current.Detail) { return $Current.Detail }
        return 'The Windows component, plan setting or device is unavailable on this target.'
    }
    if (Test-ComponentRestartPending $Item $Current) {
        return 'Windows component servicing is pending a restart.'
    }
    if ($Item.Kind -eq 'Feature' -and ($Current.Value -eq 'DisabledWithPayloadRemoved' -or
        ($Current.Parents | Where-Object Value -EQ 'DisabledWithPayloadRemoved'))) {
        return 'The feature payload is absent. Use the supported servicing source workflow first.'
    }
    if ($ForChange -and $Item.EnableHyperVManagementParents -and
        ($Current.Value -ne 'Enabled' -or ($Current.Parents | Where-Object Value -NE 'Enabled')) -and
        ($Current.Companions | Where-Object Value -EQ 'DisabledWithPayloadRemoved')) {
        return 'The Hyper-V management prerequisites could reinstall a removed platform payload on this target.'
    }
    if ($Item.Kind -eq 'PowerIndex' -and $Item.HardwareClass -and
        !(Test-PowerHardwareClass $Item.HardwareClass)) {
        return "Compatible target hardware could not be confirmed ($($Item.HardwareClass))."
    }
    if ($Current.Exists -and $Item.Kind -in 'Registry','GroupPolicy') {
        if ($Current.Type -notin 'String','ExpandString','Binary','DWord','QWord','MultiString') {
            return 'The existing registry type cannot be backed up and restored by this project.'
        }
    }
}

function Set-ConfigurationState {
    param($Item, $State, $Current, $Original = $Current, [string]$CapabilitySource)
    switch ($Item.Kind) {
        'Registry' {
            Set-RegistryState $Item.Hive $Item.Key $Item.Name $State
            if ($Item.SyncNumLock -and $State.PSObject.Properties['NumLockActive']) {
                Set-ActiveNumLock $State.NumLockActive
            }
        }
        'ManagedShellLayout' { Set-ManagedShellLayoutState $State }
        'GroupPolicy' { Set-PolicyState $Item $State }
        'Service' { [void](Invoke-WindowsNative sc @('config',$Item.Name,'start=',[string]$State.Value)) }
        'Task' {
            $task = Get-TaskObject $Item.Path
            if (!$task) { throw 'Task is no longer present.' }
            $task.Enabled = [bool]$State.Value
        }
        { $_ -in 'Feature','Capability','AppDeprovision','AppCurrentUser','InboxOneDrive' } {
            Set-ComponentState $Item $State $Current -CapabilitySource $CapabilitySource
        }
        'PowerIndex' {
            $command = if ($Item.Source -eq 'AC') { '/setacvalueindex' } else { '/setdcvalueindex' }
            [void](Invoke-WindowsNative powercfg @($command,$Item.Plan,$Item.Group,$Item.Setting,[string]$State.Value))
        }
        'ActivePowerPlan' { [void](Invoke-WindowsNative powercfg @('/setactive',[string]$State.Value)) }
        'Hibernation' { Set-HibernationState $State }
        'KeyboardWake' { Set-WakePolicyState $State $Current $Original }
        'AuditPolicy' { Set-SystemAuditState $Item.Name $State.Value }
        'FirewallNotification' {
            Set-NetFirewallProfile -Name $Item.Name -PolicyStore PersistentStore -NotifyOnListen ([string]$State.Value) -ErrorAction Stop
        }
        'TimeZone' { Set-TimeZone -Id $State.Value -ErrorAction Stop }
        'UserLanguages' { Set-LanguageListState $State }
        { $_ -in $script:InternationalKinds } { Set-InternationalSettingState $Item $State $Current }
    }
}

function Get-TargetBinding {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try { [pscustomobject]@{
        Machine = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid).MachineGuid
        Profile = $identity.User.Value
    } } finally { $identity.Dispose() }
}

function Enter-ConfigurationLock {
    $mutex = New-Object Threading.Mutex($false,'Global\Windows10ConfigurationDeployment-v1')
    try {
        if (!$mutex.WaitOne(0)) { throw 'Another configuration run is active.' }
    } catch [Threading.AbandonedMutexException] {
        Write-Warning 'The previous run was interrupted. Its saved rollback journal is still available.'
    } catch { $mutex.Dispose(); throw }
    $mutex
}

function Save-JournalEntry {
    param([string]$Folder, [int]$Sequence, $Entry)
    $file = Join-Path $Folder ('{0:d5}.json' -f $Sequence)
    $temporary = "$file.pending"
    Save-JsonFile $Entry $temporary
    [IO.File]::Move($temporary, $file)
}

function New-ConfigurationResult {
    param($Item, [string]$Status, [string]$Detail)
    if ($Item.TargetDetail) { $Detail = ($Item.TargetDetail + ' ' + $Detail).Trim() }
    [pscustomobject]@{ Id = $Item.Id; Category = $Item.Category; Status = $Status; Detail = $Detail }
}

function Write-ConfigurationResult {
    param($Result, [string]$Log)
    if ($Log) {
        Add-Content -LiteralPath $Log -Encoding UTF8 -Value (ConvertTo-Json -InputObject $Result -Compress)
    }
    $Result
}
