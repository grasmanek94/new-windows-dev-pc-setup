#requires -Version 5.1
#requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess)]
param([switch]$QuickScan)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\modules\Deployment.ps1"
Assert-WindowsPowerShell
$setPreference = Get-Command Set-MpPreference -ErrorAction Stop
if (!$PSCmdlet.ShouldProcess('Microsoft Defender Antivirus', 'Enable real-time protection and scanning')) { return }

$policyRoot = 'Software\Policies\Microsoft\Windows Defender'
$policyValues = [ordered]@{
    $policyRoot = @('DisableAntiSpyware','DisableAntiVirus')
    "$policyRoot\Real-Time Protection" = @(
        'DisableRealtimeMonitoring','DisableBehaviorMonitoring','DisableIOAVProtection','DisableOnAccessProtection',
        'DisableScanOnRealtimeEnable','DisableScriptScanning'
    )
    "$policyRoot\Scan" = @('DisableArchiveScanning','DisableEmailScanning','DisableRemovableDriveScanning')
}
$preferences = @{}
foreach ($key in @("$policyRoot\Real-Time Protection","$policyRoot\Scan")) {
    foreach ($name in $policyValues[$key]) {
        if ($setPreference.Parameters.ContainsKey($name)) { $preferences[$name] = $false }
    }
}

$mutex = Enter-ConfigurationLock
try {
    $changedPolicy = $false
    foreach ($key in $policyValues.Keys) {
        foreach ($name in $policyValues[$key]) {
            $item = [pscustomobject]@{ PolicyScope = 'Machine'; Key = $key; Name = $name }
            $current = Get-PolicyState $item
            if ($current.Exists -and !$current.Delete -and $current.Type -eq 'DWord' -and $current.Value -ne 0) {
                Set-PolicyState $item ([pscustomobject]@{ Exists = $true; Type = 'DWord'; Value = 0 })
                $changedPolicy = $true
            }
        }
    }
    if ($changedPolicy) { [void](Invoke-WindowsNative gpupdate @('/target:computer','/force','/wait:60')) }
    try {
        if ((Get-Service -Name WinDefend).Status -ne 'Running') { Start-Service -Name WinDefend }
    } catch { Write-Warning $_.Exception.Message }

    try { Set-MpPreference @preferences }
    catch { Write-Warning $_.Exception.Message }
    $activeProperties = 'AMServiceEnabled','AntivirusEnabled','RealTimeProtectionEnabled',
        'BehaviorMonitorEnabled','IoavProtectionEnabled','OnAccessProtectionEnabled'
    $effective = Get-MpComputerStatus
    $effective | Select-Object ($activeProperties + 'AMRunningMode','IsTamperProtected')
    $configured = Get-MpPreference
    $blocked = @($activeProperties | Where-Object { !$effective.$_ })
    $disabledScans = @($preferences.Keys | Where-Object { $configured.$_ })
    if ($blocked.Count -or $disabledScans.Count) {
        $outstanding = ($blocked + $disabledScans) -join ', '
        throw "Defender still reports inactive protection or scanning for $outstanding. Check Windows Security for the active antivirus provider, policy, and any pending restart."
    }
    if ($QuickScan) { Start-MpScan -ScanType QuickScan }
} finally {
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}
