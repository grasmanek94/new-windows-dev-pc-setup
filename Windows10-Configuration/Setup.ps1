#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$ManifestPath,
    [string[]]$Include,
    [string[]]$Skip,
    [ValidateSet('All','Machine','CurrentUser')][string]$Scope = 'All',
    [ValidateSet('All','Security','SystemChanges','Components','Hardware')][string[]]$OptIn,
    [switch]$Apply,
    [switch]$DryRun,
    [string]$CapabilitySource
)
$ErrorActionPreference = 'Stop'
if ($Apply -and $DryRun) { throw 'Choose Apply or DryRun.' }
$restrictRiskGroups = $PSBoundParameters.ContainsKey('OptIn') -and 'All' -notin $OptIn
. "$PSScriptRoot\modules\Deployment.ps1"
if (!$ManifestPath) { $ManifestPath = Join-Path $PSScriptRoot 'configuration.json' }
if ($CapabilitySource) {
    $sourceDirectory = Get-Item -LiteralPath $CapabilitySource
    if ($sourceDirectory -isnot [IO.DirectoryInfo]) { throw 'CapabilitySource must be a Windows Features on Demand folder.' }
    $CapabilitySource = $sourceDirectory.FullName
}
$manifest = Import-Configuration $ManifestPath
$items = @(Select-ConfigurationEntry $manifest $Include $Skip $Scope)
if (!$items) { throw 'No automated settings were selected.' }
$elevated = Test-Administrator
$write = !$DryRun -and !$WhatIfPreference -and (!$PSBoundParameters.ContainsKey('Apply') -or $Apply)
if ($write -and !$elevated -and @($items | Where-Object {
    $_.Admin -and (!$restrictRiskGroups -or !(@($_.Risk | Where-Object { $_ -notin $OptIn }).Count))
}).Count) {
    throw 'The selected settings require a 64-bit elevated Windows PowerShell window. Use -Scope CurrentUser for the signed-in profile.'
}
$mutex = $null
$folder = $null
$log = $null
$sequence = 0
$changedPlans = New-Object 'System.Collections.Generic.HashSet[string]'
$powerTarget = $null
$preferPerformance = [bool]($items | Where-Object { $_.Kind -eq 'ActivePowerPlan' -and $_.Desired.Value -eq 'HighPerformance' })
try {
    if ($write) {
        $mutex = Enter-ConfigurationLock
        $run = '{0:yyyyMMddTHHmmssZ}-{1}' -f [DateTime]::UtcNow,([guid]::NewGuid().ToString('N').Substring(0,8))
        $folder = Join-Path $PSScriptRoot "backups\$run"
        $log = Join-Path $PSScriptRoot "logs\$run.setup.jsonl"
        [void](New-Item -Path $folder -ItemType Directory -Force)
        [void](New-Item -Path (Split-Path -Parent $log) -ItemType Directory -Force)
        Save-JsonFile ([pscustomobject]@{ Schema = 1; Target = Get-TargetBinding; Run = $run }) (Join-Path $folder 'target.json')
        Write-Information "Rollback journal: $folder`nDeployment log: $log" -InformationAction Continue
    }

    foreach ($item in $items) {
        $result = $null
        $required = @($item.Risk | Where-Object { $restrictRiskGroups -and $_ -notin $OptIn })
        if ($required.Count) {
            $result = New-ConfigurationResult $item 'OptInRequired' ($required -join ', ')
        } elseif ($item.Admin -and !$elevated) {
            $result = New-ConfigurationResult $item 'NeedsAdministrator' 'Run the preview elevated for a complete comparison.'
        } else {
            try {
                $item = Resolve-PowerItem $item ([ref]$powerTarget) $preferPerformance
                $current = Get-ConfigurationState $item
                $desired = Get-DesiredConfigurationState $item $current
                $alternative = Get-ConfigurationAlternativeMatch $item $current
                $unsupported = Get-UnsupportedReason $item $current -ForChange
                if ($current.NotApplicable) { $result = New-ConfigurationResult $item 'NotApplicable' $current.Detail }
                elseif ($alternative) { $result = $alternative }
                elseif ($unsupported) { $result = New-ConfigurationResult $item 'Unsupported' $unsupported }
                elseif (Test-ConfigurationState $item $current $desired) {
                    $result = New-ConfigurationResult $item 'AlreadyMatches' $current.Limitation
                } elseif (!$write -or !$PSCmdlet.ShouldProcess($item.Id, $item.Description)) {
                    $detail = ($item.Description + ' ' + $current.Limitation).Trim()
                    $result = New-ConfigurationResult $item 'WouldChange' $detail
                } else {
                    Save-JournalEntry $folder (++$sequence) ([pscustomobject]@{
                        Item = $item; Before = $current; Expected = $desired
                    })
                    Set-ConfigurationState $item $desired $current -CapabilitySource $CapabilitySource
                    if ($item.Kind -eq 'PowerIndex') { [void]$changedPlans.Add($item.Plan) }
                    $after = Get-ConfigurationState $item
                    if (Test-ConfigurationState $item $after $desired) {
                        $detail = ($item.Refresh + ' ' + $after.Limitation).Trim()
                        $result = New-ConfigurationResult $item 'Applied' $detail
                    } elseif (Test-ComponentRestartPending $item $after) {
                        $result = New-ConfigurationResult $item 'PendingRestart' $item.Refresh
                    } else { throw 'The readback differs after the write.' }
                }
            } catch {
                $result = New-ConfigurationResult $item 'Failed' $_.Exception.Message
            }
        }
        Write-ConfigurationResult $result $log
    }
    if ($changedPlans.Count) {
        try { Update-ActivePowerIndexes $changedPlans }
        catch { Write-Warning "Power indexes were written but reactivation failed. $($_.Exception.Message)" }
    }
} finally {
    if ($mutex) { $mutex.ReleaseMutex(); $mutex.Dispose() }
}
