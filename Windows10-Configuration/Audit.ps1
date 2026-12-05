#requires -Version 5.1
[CmdletBinding()]
param([string]$OutputPath)
$ErrorActionPreference = 'Stop'
if (!$OutputPath) { $OutputPath = Join-Path $PSScriptRoot 'audit\windows.json' }
. "$PSScriptRoot\modules\Inventory.ps1"
. "$PSScriptRoot\modules\Power.ps1"
. "$PSScriptRoot\modules\AuditInventory.ps1"
Assert-WindowsPowerShell

$report = [ordered]@{
    Schema = 1
    OS = Get-WindowsIdentity
    Elevated = Test-Administrator
    CollectedUtc = [DateTime]::UtcNow.ToString('o')
    Inventory = [ordered]@{}
    Coverage = [ordered]@{}
}
function Collect {
    param([string]$Area, [scriptblock]$Query)
    Write-Verbose "Reading $Area"
    try {
        $report.Inventory[$Area] = @(& $Query)
        $report.Coverage[$Area] = 'Read'
        if ($report.Inventory[$Area].Count -eq 0) { $report.Coverage[$Area] = 'No records returned' }
    } catch {
        $report.Coverage[$Area] = "Unavailable ($($_.CategoryInfo.Category); $($_.Exception.GetType().Name))"
    }
}

Collect Registry { Get-SelectedRegistry }
Collect LocalPolicy { Get-LocalPolicyInventory }
Collect PolicyRegistry { Get-WindowsPolicyRegistry }
Collect PolicyTemplates { Get-PolicyTemplateInventory @($report.Inventory.LocalPolicy + $report.Inventory.PolicyRegistry) }
Collect GpoArtifacts {
    foreach ($kind in 'GroupPolicy','GroupPolicyUsers') {
        foreach ($relative in 'gpt.ini','Machine\Registry.pol','User\Registry.pol',
                'Machine\Microsoft\Windows NT\SecEdit\GptTmpl.inf','Machine\Microsoft\Windows NT\Audit\audit.csv',
                'Machine\Scripts\scripts.ini','User\Scripts\scripts.ini','Machine\Preferences','User\Preferences') {
            [pscustomobject]@{ Type = $kind; Artifact = $relative; Present = Test-Path -LiteralPath (
                Join-Path $env:SystemRoot "System32\$kind\$relative") }
        }
    }
    $perPrincipal = @(Get-ChildItem -LiteralPath "$env:SystemRoot\System32\GroupPolicyUsers" -Directory -ErrorAction SilentlyContinue)
    [pscustomobject]@{ Type = 'GroupPolicyUsers'; PerPrincipalDirectories = $perPrincipal.Count }
}
Collect JoinState {
    $lines = Invoke-WindowsNative dsregcmd @('/status')
    foreach ($line in $lines) {
        if ($line -match '^\s*(AzureAdJoined|EnterpriseJoined|DomainJoined|WorkplaceJoined)\s*:\s*(YES|NO)\s*$') {
            [pscustomobject]@{ Test = $Matches[1]; Result = $Matches[2] }
        }
    }
}
Collect RSoP {
    foreach ($scope in 'computer','user') {
        try {
            $lines = Invoke-WindowsNative gpresult @('/r','/scope',$scope)
            [pscustomobject]@{
                Scope = $scope
                LocalGroupPolicyListed = [bool]($lines -match '^\s*Local Group Policy\s*$')
            }
        } catch { [pscustomobject]@{ Scope = $scope; Result = 'Unavailable' } }
    }
}
Collect AccountPolicy {
    Invoke-WindowsNative net @('accounts') | Where-Object {
        $_ -match '^\s*(Force user logoff|Minimum password age|Maximum password age|Minimum password length|Length of password history maintained|Lockout threshold|Lockout duration|Lockout observation window|Computer role).*:\s*(\d+|Never|None|Unlimited|WORKSTATION)\s*$'
    }
}
Collect AdvancedAudit {
    $lines = Invoke-WindowsNative auditpol @('/get','/category:*','/r')
    foreach ($row in ($lines | ConvertFrom-Csv)) {
        if ($row.'Subcategory GUID' -match '^\{[a-f0-9-]{36}\}$' -and $row.'Inclusion Setting' -match '^(No Auditing|Success|Failure|Success and Failure)$') {
            [pscustomobject]@{ Name = $row.Subcategory; Guid = $row.'Subcategory GUID'; Setting = $row.'Inclusion Setting' }
        }
    }
}
Collect LocalAuditPolicy {
    $path = Join-Path $env:SystemRoot 'System32\GroupPolicy\Machine\Microsoft\Windows NT\Audit\audit.csv'
    if (Test-Path -LiteralPath $path) {
        foreach ($row in (Import-Csv -LiteralPath $path)) {
            if ($row.'Subcategory GUID' -match '^\{[a-f0-9-]{36}\}$' -and $row.'Setting Value' -match '^[0-3]$' -and
                (!$row.'Policy Target' -or $row.'Policy Target' -eq 'System')) {
                [pscustomobject]@{ Subcategory = $row.Subcategory; Guid = $row.'Subcategory GUID'; Value = [int]$row.'Setting Value' }
            }
        }
    }
}
Collect Services { Get-WindowsServiceInventory }
Collect KeyWindowsServices { Get-KeyWindowsServiceInventory }
Collect Tasks { Get-WindowsTaskInventory }
Collect WindowsApps {
    Get-AppxPackage -ErrorAction Stop | Where-Object { $_.Name -match '^(Microsoft\.|Windows\.|MicrosoftWindows\.|MicrosoftCorporationII\.)[A-Za-z0-9._]+$' } |
        Sort-Object Name -Unique | Select-Object Name,Version,NonRemovable,IsFramework,SignatureKind
}
Collect DeprovisionMarkers {
    $path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore\Deprovisioned'
    if (Test-Path -LiteralPath $path) {
        Get-ChildItem -LiteralPath $path | ForEach-Object PSChildName |
            Where-Object { $_ -match '^(Microsoft\.|MicrosoftWindows\.|windows\.|MicrosoftCorporationII\.)[A-Za-z0-9._]+_8wekyb3d8bbwe$' }
    }
}
Collect CBSUpdates {
    $path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\Packages'
    Get-ChildItem -LiteralPath $path | Where-Object { $_.PSChildName -match '^Package_for_(RollupFix|ServicingStack[0-9]*|KB[0-9]+)~31bf3856ad364e35~[a-z0-9]+~~[0-9.]+$' } |
        ForEach-Object {
            $state = $_.GetValue('CurrentState')
            if ($state -in 112,128) { [pscustomobject]@{ Name = $_.PSChildName; State = $state } }
        }
}
Collect Hotfixes { Get-HotFix -ErrorAction Stop | Select-Object -ExpandProperty HotFixID | Where-Object { $_ -match '^KB\d+$' } }
foreach ($area in 'Features','Capabilities','ProvisionedApps') {
    if (!$report.Elevated) { $report.Coverage[$area] = 'Requires an elevated read-only audit'; continue }
    Collect $area { Get-WindowsServicingInventory $area }
}
Collect OptionalFeatureCim {
    Get-CimInstance Win32_OptionalFeature -Property Name,InstallState -ErrorAction Stop | Select-Object Name,InstallState
}
Collect PowerPlans {
    foreach ($plan in (Get-PowerSchemeInventory)) {
        [pscustomobject]@{ Id = $plan.Id; Name = $plan.Name; Active = $plan.Active
            Settings = @(Get-PowerSettingInventory $plan.Id) }
    }
}
Collect Sleep { Invoke-WindowsNative powercfg @('/a') }
Collect WakeDevices {
    foreach ($mode in 'wake_armed','wake_programmable') {
        $names = @(Invoke-WindowsNative powercfg @('/devicequery',$mode) | Where-Object { $_ -and $_ -notmatch '^NONE$' })
        [pscustomobject]@{
            Mode = $mode; Count = $names.Count
            Categories = @($names | ForEach-Object {
                switch -Regex ($_) {
                    'keyboard|tastatur|toetsenbord' { 'Keyboard'; break }
                    'mouse|maus|muis|pointer' { 'Pointer'; break }
                    'network|ethernet|wireless|wi-fi' { 'Network'; break }
                    'USB' { 'USB'; break }
                    default { 'Other' }
                }
            } | Group-Object | Select-Object Name,Count)
        }
    }
}
Collect Boot {
    Invoke-WindowsNative bcdedit @('/enum','{current}') | Where-Object {
        $_ -match '^(recoveryenabled|bootmenupolicy|bootstatuspolicy|hypervisorlaunchtype|vsmlaunchtype|nx|testsigning|nointegritychecks|debug|bootlog|safeboot|useplatformclock|disabledynamictick|tscsyncpolicy|numproc|truncatememory)\s+\w+\s*$'
    }
}
Collect Recovery {
    Invoke-WindowsNative reagentc @('/info') | Where-Object { $_ -match '^\s*Windows RE status:\s+(Enabled|Disabled)\s*$' }
}
Collect Environment {
    foreach ($scope in 'Machine','User') {
        foreach ($name in 'Path','PATHEXT','TEMP','TMP','ComSpec','windir','PSModulePath','NUMBER_OF_PROCESSORS','PROCESSOR_ARCHITECTURE') {
            $value = [Environment]::GetEnvironmentVariable($name, $scope)
            [pscustomobject]@{ Scope = $scope; Name = $name; Defined = $null -ne $value
                PathEntries = if ($name -in 'Path','PSModulePath' -and $value) { @($value -split ';' | Where-Object { $_ }).Count } }
        }
    }
}
Collect Locale {
    [pscustomobject]@{ Culture = (Get-Culture).Name; UICulture = (Get-UICulture).Name
        SystemLocale = (Get-WinSystemLocale).Name; TimeZone = (Get-TimeZone).Id
        Languages = @(foreach ($language in (Get-WinUserLanguageList)) {
            [pscustomobject]@{ LanguageTag = $language.LanguageTag
                InputMethodTips = @($language.InputMethodTips); Handwriting = $language.Handwriting
                Spellchecking = $language.Spellchecking }
        }) }
}
Collect PrivacyConsent { Get-WindowsConsentInventory }
Collect SoundEvents { Get-WindowsSoundInventory }
Collect AudioDevices {
    foreach ($direction in 'Render','Capture') {
        $states = @(Get-ChildItem -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\$direction" |
            ForEach-Object { $_.GetValue('DeviceState') })
        [pscustomobject]@{ Direction = $direction; Count = $states.Count
            States = @($states | Group-Object | Select-Object Name,Count) }
    }
}
Collect Display {
    Add-Type -AssemblyName System.Windows.Forms
    foreach ($screen in [Windows.Forms.Screen]::AllScreens) {
        [pscustomobject]@{ Primary = $screen.Primary; Width = $screen.Bounds.Width; Height = $screen.Bounds.Height
            X = $screen.Bounds.X; Y = $screen.Bounds.Y; BitsPerPixel = $screen.BitsPerPixel }
    }
}
Collect VideoController {
    Get-CimInstance Win32_VideoController -Property CurrentRefreshRate,CurrentBitsPerPixel,VideoModeDescription,DriverVersion -ErrorAction Stop |
        Select-Object CurrentRefreshRate,CurrentBitsPerPixel,VideoModeDescription,DriverVersion
}
Collect DisplayPreferences {
    foreach ($path in 'HKCU:\Control Panel\Desktop\PerMonitorSettings',
            'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers\Configuration',
            'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences',
            'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ICM\RegisteredProfiles') {
        if (!(Test-Path -LiteralPath $path)) { continue }
        $key = Get-Item -LiteralPath $path
        try {
            [pscustomobject]@{ Mechanism = $path; Values = $key.ValueCount; Subkeys = $key.SubKeyCount
                DpiOffsets = if ($path -like '*PerMonitorSettings') { @(
                    Get-ChildItem -LiteralPath $path | ForEach-Object { $_.GetValue('DpiValue') } |
                        Where-Object { $_ -is [int] } ) } }
        } finally { $key.Dispose() }
    }
}
Collect Processor {
    Get-CimInstance Win32_Processor -Property Manufacturer,NumberOfCores,NumberOfLogicalProcessors,MaxClockSpeed -ErrorAction Stop |
        Select-Object Manufacturer,NumberOfCores,NumberOfLogicalProcessors,MaxClockSpeed
}
Collect Pagefile {
    $state = Get-CimInstance Win32_ComputerSystem -Property AutomaticManagedPagefile -ErrorAction Stop
    [pscustomobject]@{ AutomaticManaged = $state.AutomaticManagedPagefile
        Sizes = @(Get-CimInstance Win32_PageFileSetting -Property InitialSize,MaximumSize -ErrorAction Stop | Select-Object InitialSize,MaximumSize) }
}
Collect Storage {
    Get-PhysicalDisk -ErrorAction Stop | Select-Object MediaType,BusType,HealthStatus,Size
}
Collect FileSystemSettings {
    foreach ($test in 'DisableDeleteNotify','DisableLastAccess','Disable8dot3','EncryptPagingFile') {
        try {
            Invoke-WindowsNative fsutil @('behavior','query',$test) | Where-Object {
                $_ -match '^\s*(NTFS|ReFS|disablelastaccess|disable8dot3|encryptpagingfile|NTFS DisableDeleteNotify|ReFS DisableDeleteNotify)\b[\p{L}\p{N}\p{Zs}()=.-]*$'
            }
        } catch { [pscustomobject]@{ Query = $test; Result = 'Unavailable' } }
    }
}
Collect ThemeAssets {
    foreach ($target in @(
        @{ Key = 'Control Panel\Desktop'; Name = 'WallPaper' },
        @{ Key = 'Software\Microsoft\Windows\CurrentVersion\Themes'; Name = 'CurrentTheme' }
    )) {
        $state = Get-RegistryState "HKCU:\$($target.Key)" $target.Name
        $kind = if (!$state.Exists -or !$state.Value) { 'Absent' } elseif (
            [Environment]::ExpandEnvironmentVariables([string]$state.Value).StartsWith("$env:SystemRoot\", 'OrdinalIgnoreCase')) {
            'Windows asset'
        } else { 'External or generated asset' }
        [pscustomobject]@{ Name = $target.Name; Kind = $kind }
    }
}
Collect Defender {
    Get-MpComputerStatus -ErrorAction Stop | Select-Object AMServiceEnabled,AntivirusEnabled,AntispywareEnabled,BehaviorMonitorEnabled,IoavProtectionEnabled,NISEnabled,OnAccessProtectionEnabled,RealTimeProtectionEnabled,IsTamperProtected
    Get-MpPreference -ErrorAction Stop | Select-Object DisableRealtimeMonitoring,DisableBehaviorMonitoring,DisableIOAVProtection,DisableScriptScanning,MAPSReporting,SubmitSamplesConsent,PUAProtection,EnableNetworkProtection,EnableControlledFolderAccess,ScanScheduleDay,ScanScheduleTime
}
Collect ExploitProtection { Get-ProcessMitigation -System -ErrorAction Stop | Select-Object DEP,ASLR,CFG,SEHOP }
Collect Firewall {
    Get-NetFirewallProfile -PolicyStore ActiveStore -ErrorAction Stop |
        Select-Object Name,Enabled,DefaultInboundAction,DefaultOutboundAction,AllowInboundRules,AllowLocalFirewallRules,AllowLocalIPsecRules,NotifyOnListen,LogAllowed,LogBlocked
}
Collect FirewallRules {
    Get-NetFirewallRule -PolicyStore ActiveStore -ErrorAction Stop | Where-Object {
        $_.Name -match '^(NETDIS|FPS|WSD|RemoteDesktop|CoreNet|ICMP)[A-Za-z0-9._-]{1,85}$'
    } | Select-Object Name,@{n='Enabled';e={[string]$_.Enabled}},@{n='Profile';e={[string]$_.Profile}},
        @{n='Direction';e={[string]$_.Direction}},@{n='Action';e={[string]$_.Action}},
        @{n='PolicySourceType';e={[string]$_.PolicyStoreSourceType}}
}
Collect FirewallRegistry {
    foreach ($profile in 'DomainProfile','StandardProfile','PublicProfile') {
        foreach ($name in 'EnableFirewall','DefaultInboundAction','DefaultOutboundAction','DisableNotifications','DoNotAllowExceptions') {
            $state = Get-RegistryState "HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\$profile" $name
            if ($state.Exists) { [pscustomobject]@{ Profile = $profile; Name = $name; Value = $state.Value } }
        }
    }
}
Collect TcpGlobal {
    Invoke-WindowsNative netsh @('interface','tcp','show','global') | Where-Object {
        $_ -match '^\s*[A-Za-z][A-Za-z0-9 /()-]+:\s*[A-Za-z0-9 -]+$'
    }
}
Collect Network {
    $profiles = @(Get-NetConnectionProfile -ErrorAction Stop | Group-Object NetworkCategory | Select-Object Name,Count)
    $dns = @(Get-DnsClientServerAddress -ErrorAction Stop | ForEach-Object {
        [pscustomobject]@{ AddressFamily = [string]$_.AddressFamily; ServerCount = @($_.ServerAddresses).Count }
    })
    $adapters = @(Get-NetIPInterface -ErrorAction Stop | Select-Object AddressFamily,Dhcp,Forwarding,AutomaticMetric,NlMtu)
    [pscustomobject]@{ Categories = $profiles; Dns = $dns; AdapterPreferences = $adapters }
}
Collect Sharing {
    Get-SmbServerConfiguration -ErrorAction Stop | Select-Object EnableSMB1Protocol,EnableSMB2Protocol,EnableSecuritySignature,RequireSecuritySignature,EncryptData,RejectUnencryptedAccess,EnableMultiChannel
    Get-SmbClientConfiguration -ErrorAction Stop | Select-Object EnableInsecureGuestLogons,EnableSecuritySignature,RequireSecuritySignature,EnableMultiChannel
}
Collect DefaultAssociations { Get-WindowsAssociationInventory }
Collect ShellIntegration { Get-WindowsShellInventory }
Collect Virtualization {
    if (-not (Get-Command Get-VM -ErrorAction SilentlyContinue)) { return }
    [pscustomobject]@{ HyperVRegisteredVmCount = @(Get-VM -ErrorAction Stop).Count }
}

$fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
Save-JsonFile $report $fullPath
[pscustomobject]@{ Saved = $fullPath; Probes = $report.Coverage.Count
    Unavailable = @($report.Coverage.Values | Where-Object { $_ -match 'Unavailable|Requires' }).Count }
