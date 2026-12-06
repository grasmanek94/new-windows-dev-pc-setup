#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$ManifestPath,
    [string[]]$Include,
    [string[]]$Skip,
    [ValidateSet('All','Machine','CurrentUser')][string]$Scope = 'All',
    [string]$DeploymentLog,
    [string]$ReportPath
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\modules\Deployment.ps1"
if (!$ManifestPath) { $ManifestPath = Join-Path $PSScriptRoot 'configuration.json' }
$manifest = Import-Configuration $ManifestPath
$elevated = Test-Administrator
$last = @{}
if ($DeploymentLog) {
    foreach ($line in (Get-Content -LiteralPath $DeploymentLog -Encoding UTF8)) {
        $row = $line | ConvertFrom-Json
        $last[$row.Id] = $row
    }
}
$items = @(Select-ConfigurationEntry $manifest $Include $Skip $Scope)
$powerTarget = $null
$preferPerformance = [bool]($items | Where-Object { $_.Kind -eq 'ActivePowerPlan' -and $_.Desired.Value -eq 'HighPerformance' })
$results = @(foreach ($item in $items) {
    try {
        if ($item.Admin -and !$elevated) {
            $result = New-ConfigurationResult $item 'NeedsAdministrator' 'Verify in an elevated window.'
        } else {
            $item = Resolve-PowerItem $item ([ref]$powerTarget) $preferPerformance
            $actual = Get-ConfigurationState $item
            $desired = Get-DesiredConfigurationState $item $actual
            $alternative = Get-ConfigurationAlternativeMatch $item $actual
            $unsupported = Get-UnsupportedReason $item $actual
            if ($actual.NotApplicable) {
                $result = New-ConfigurationResult $item 'NotApplicable' $actual.Detail
            } elseif ($alternative) {
                $result = $alternative
            } elseif (Test-ComponentRestartPending $item $actual) {
                $result = New-ConfigurationResult $item 'PendingRestart' $unsupported
            } elseif ($unsupported -and ($actual.Exists -or $item.Kind -notin 'Service','Task')) {
                $result = New-ConfigurationResult $item 'Unsupported' $unsupported
            } elseif (!$actual.Exists -and $desired.Exists -and $item.Kind -in 'Registry','GroupPolicy','Service','Task','ManagedShellLayout') {
                $result = New-ConfigurationResult $item 'Missing' 'The configured entry or Windows object is absent.'
            } elseif (!(Test-ConfigurationState $item $actual $desired)) {
                $result = New-ConfigurationResult $item 'Differs' 'The live state differs from the manifest.'
            } elseif ($item.Kind -eq 'SystemInternational' -and
                ((Get-WinSystemLocale -ErrorAction Stop).Name -ne $desired.Value.Locale -or
                [Text.Encoding]::Default.CodePage -ne [int]$desired.Value.CodePages.ACP)) {
                $result = New-ConfigurationResult $item 'NeedsRestartCheck' 'The configured system locale and code pages match. Restart and recheck the active locale and ANSI code page in a new Windows PowerShell process.'
            } elseif ($item.Kind -eq 'UserInternational' -and $item.ExpectedDisplayLanguage -and
                (Get-UICulture).Name -ne $item.ExpectedDisplayLanguage) {
                $result = New-ConfigurationResult $item 'NeedsSignInCheck' 'The profile configuration matches. Sign out and check the active Windows display language.'
            } elseif ($item.Kind -eq 'FirewallNotification') {
                $live = Get-FirewallNotificationState $item.Name -Effective
                if (Test-ConfigurationState $item $live $desired) {
                    $result = New-ConfigurationResult $item 'Matches' 'The local preference and active firewall profile agree.'
                } else {
                    $result = New-ConfigurationResult $item 'PolicyNotEffective' 'The local preference matches. Review the active firewall policy.'
                }
            } elseif ($item.Kind -eq 'GroupPolicy') {
                $hive = if ($item.PolicyScope -eq 'Machine') { 'HKLM' } else { 'HKCU' }
                $live = Get-RegistryState "${hive}:\$($item.Key)" $item.Name
                $expected = $desired
                if ($desired.Delete) { $expected = [pscustomobject]@{ Exists = $false } }
                if (Test-ConfigurationState ([pscustomobject]@{ Kind = 'Registry' }) $live $expected) {
                    $result = New-ConfigurationResult $item 'Matches' 'Local policy file and live registry agree.'
                } else {
                    $result = New-ConfigurationResult $item 'PolicyNotEffective' 'Local policy matches. Check policy processing after restart or sign-in and review effective policy.'
                }
            } else { $result = New-ConfigurationResult $item 'Matches' $actual.Limitation }
        }
    } catch { $result = New-ConfigurationResult $item 'VerificationFailed' $_.Exception.Message }
    if ($last.ContainsKey($item.Id)) {
        $result | Add-Member -NotePropertyName DeploymentStatus -NotePropertyValue $last[$item.Id].Status
        $result | Add-Member -NotePropertyName DeploymentDetail -NotePropertyValue $last[$item.Id].Detail
    }
    $result
})
$results += @(foreach ($item in $manifest.Manual) {
    if ((!$Include -or $item.Category -in $Include) -and $item.Category -notin $Skip -and
        ($Scope -eq 'All' -or $Scope -eq $item.Scope)) {
        New-ConfigurationResult $item 'ManualReview' $item.Detail
    }
})
if ($ReportPath) {
    Save-JsonFile $results ($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ReportPath))
}
$results
