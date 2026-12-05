#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$Backup,
    [switch]$Apply
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\modules\Deployment.ps1"
Assert-WindowsPowerShell
$folder = (Resolve-Path -LiteralPath $Backup).ProviderPath
$metadata = Get-Content -LiteralPath (Join-Path $folder 'target.json') -Encoding UTF8 -Raw | ConvertFrom-Json
$target = Get-TargetBinding
if ($metadata.Schema -ne 1 -or $metadata.Target.Machine -ne $target.Machine) { throw 'Backup belongs to a different target.' }
$entries = @(Get-ChildItem -LiteralPath $folder -File | Where-Object Name -Match '^\d{5}\.json$' | Sort-Object Name -Descending |
    ForEach-Object { Get-Content -LiteralPath $_.FullName -Encoding UTF8 -Raw | ConvertFrom-Json })
if (@($entries | Where-Object { $_.Item.Scope -eq 'CurrentUser' }).Count -and $metadata.Target.Profile -ne $target.Profile) {
    throw 'Run rollback from the same user account as Setup.'
}
$write = $Apply -and !$WhatIfPreference
if ($write -and !(Test-Administrator) -and @($entries | Where-Object { $_.Item.Admin }).Count) {
    throw 'This backup contains settings that require an administrator.'
}
$mutex = $null
$log = $null
$changedPlans = New-Object 'System.Collections.Generic.HashSet[string]'
try {
    if ($write) {
        $mutex = Enter-ConfigurationLock
        $log = Join-Path $PSScriptRoot ('logs\{0}.{1:yyyyMMddTHHmmssfffZ}.rollback.jsonl' -f $metadata.Run,[DateTime]::UtcNow)
    }
    foreach ($entry in $entries) {
        $item = $entry.Item
        try {
            $current = Get-ConfigurationState $item
            if (Test-ConfigurationState $item $current $entry.Before) {
                $result = New-ConfigurationResult $item 'AlreadyRestored' ''
            } elseif (Test-ComponentRestartPending $item $current) {
                $result = New-ConfigurationResult $item 'PendingRestart' 'Restart to finish Windows servicing before retrying rollback.'
            } elseif ($item.Kind -eq 'InboxOneDrive' -and $entry.Before.Value) {
                $result = New-ConfigurationResult $item 'ManualRestore' 'Reinstall Microsoft OneDrive using its signed installer.'
            } elseif ($item.Kind -in 'AppDeprovision','AppCurrentUser' -and $entry.Before.Value) {
                $result = New-ConfigurationResult $item 'ManualRestore' 'Reinstall or provision the original signed package and dependencies.'
            } else {
                $matchesExpected = Test-ConfigurationState $item $current $entry.Expected
                if ($item.Kind -eq 'KeyboardWake' -and (Test-PartialWakeChange $current $entry.Before $entry.Expected)) {
                    $matchesExpected = $true
                }
                if (!$matchesExpected) {
                    $result = New-ConfigurationResult $item 'Conflict' 'Current state differs from both the backup and the intended change. Review it before overriding.'
                } elseif (!$write -or !$PSCmdlet.ShouldProcess($item.Id, 'Restore prior target state')) {
                    $result = New-ConfigurationResult $item 'WouldRestore' ''
                } else {
                    Set-ConfigurationState $item $entry.Before $current $entry.Before
                    if ($item.Kind -eq 'PowerIndex') { [void]$changedPlans.Add($item.Plan) }
                    $after = Get-ConfigurationState $item
                    if (Test-ConfigurationState $item $after $entry.Before) {
                        $result = New-ConfigurationResult $item 'Restored' $item.Refresh
                    } elseif (Test-ComponentRestartPending $item $after) {
                        $result = New-ConfigurationResult $item 'PendingRestart' $item.Refresh
                    } else { throw 'The rollback readback differs.' }
                }
            }
        } catch { $result = New-ConfigurationResult $item 'RollbackFailed' $_.Exception.Message }
        Write-ConfigurationResult $result $log
    }
    if ($changedPlans.Count) {
        try { Update-ActivePowerIndexes $changedPlans }
        catch { Write-Warning "Restored power indexes need reactivation. $($_.Exception.Message)" }
    }
} finally {
    if ($mutex) { $mutex.ReleaseMutex(); $mutex.Dispose() }
}
