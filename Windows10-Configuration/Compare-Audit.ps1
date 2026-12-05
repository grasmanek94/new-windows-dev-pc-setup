#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Reference,
    [string]$Source,
    [switch]$AllowPatchDifference,
    [string]$ReportPath
)
$ErrorActionPreference = 'Stop'
if (!$Source) { $Source = Join-Path $PSScriptRoot 'audit\source.json' }
. "$PSScriptRoot\modules\Inventory.ps1"
$sourceAudit = Get-Content -LiteralPath $Source -Raw -Encoding UTF8 | ConvertFrom-Json
$referenceAudit = Get-Content -LiteralPath $Reference -Raw -Encoding UTF8 | ConvertFrom-Json
if ($sourceAudit.Schema -ne 1 -or $referenceAudit.Schema -ne 1) { throw 'Both input files must be Audit.ps1 snapshots.' }
foreach ($property in 'Edition','Release','Build','Architecture') {
    if ($sourceAudit.OS.$property -ne $referenceAudit.OS.$property) { throw "Reference $property differs." }
}
if ($sourceAudit.OS.Revision -ne $referenceAudit.OS.Revision) {
    if (!$AllowPatchDifference) { throw 'Patch revisions differ. Specify AllowPatchDifference for an approximate comparison.' }
    Write-Warning 'Patch revisions differ. The report could reflect servicing changes.'
}

function Get-ComparableRecords {
    param([string]$Area, $Rows)
    :records foreach ($row in $Rows) {
        switch ($Area) {
            { $_ -in 'Registry','PolicyRegistry','LocalPolicy' } {
                if (!$row.Key) { continue records }
                $scope = if ($row.Hive) { $row.Hive } else { $row.Scope }
                $entry = "$scope\$($row.Key) [$($row.Name)]"
                $data = [ordered]@{ Type = $row.Type; Data = $row.Data }
                $status = $row.Status
            }
            'Services' {
                if (!$row.Name) { continue records }
                $entry = $row.Name
                $data = [ordered]@{ Start = $row.Start; Delayed = $row.Delayed }
                $status = 'Observed'
            }
            'KeyWindowsServices' {
                if (!$row.Name) { continue records }
                $entry = $row.Name; $data = $row.Start; $status = 'Observed'
            }
            'Tasks' {
                if (!$row.Path) { continue records }
                $entry = $row.Path; $data = $row.Enabled; $status = 'Observed'
            }
            'OptionalFeatureCim' { $entry = $row.Name; $data = $row.InstallState; $status = 'Observed' }
            'Features' { $entry = $row.FeatureName; $data = $row.State; $status = 'Observed' }
            'Capabilities' { $entry = $row.Name; $data = $row.State; $status = 'Observed' }
            'WindowsApps' { $entry = $row.Name; $data = 'Registered'; $status = 'Observed' }
            'ProvisionedApps' { $entry = $row.DisplayName; $data = 'Provisioned'; $status = 'Observed' }
            'DeprovisionMarkers' { $entry = [string]$row; $data = 'Marker present'; $status = 'Observed' }
            'AdvancedAudit' { $entry = "$($row.Name) $($row.Guid)"; $data = $row.Setting; $status = 'Observed' }
            'Firewall' {
                $entry = $row.Name
                $data = [ordered]@{ Enabled = $row.Enabled; DefaultInboundAction = $row.DefaultInboundAction
                    DefaultOutboundAction = $row.DefaultOutboundAction; AllowInboundRules = $row.AllowInboundRules
                    AllowLocalFirewallRules = $row.AllowLocalFirewallRules; AllowLocalIPsecRules = $row.AllowLocalIPsecRules
                    NotifyOnListen = $row.NotifyOnListen; LogAllowed = $row.LogAllowed; LogBlocked = $row.LogBlocked }
                $status = 'Observed'
            }
            'FirewallRules' {
                $entry = $row.Name
                $data = [ordered]@{ Enabled = $row.Enabled; Profile = $row.Profile; Action = $row.Action; Direction = $row.Direction }
                $status = 'Observed'
            }
            'PrivacyConsent' {
                $entry = "$($row.Hive)\$($row.Capability)\$($row.App)"
                $data = $row.Value; $status = 'Observed'
            }
            'Locale' {
                foreach ($name in 'Culture','UICulture','SystemLocale','TimeZone','Languages') {
                    [pscustomobject]@{ Key = $name; Value = $row.$name; Status = 'Observed' }
                }
                continue records
            }
            'SoundEvents' {
                $entry = "$($row.App)\$($row.Event)\$($row.Scheme)"
                $data = [ordered]@{ Kind = $row.Kind; File = if ($row.Kind -eq 'WindowsMedia') { $row.File } else { $null } }
                $status = if ($row.Kind -eq 'CustomAsset') { 'Redacted' } else { 'Observed' }
            }
            'PowerPlans' {
                [pscustomobject]@{ Key = "$($row.Id) active"; Value = $row.Active; Status = 'Observed' }
                foreach ($setting in $row.Settings) {
                    [pscustomobject]@{ Key = "$($row.Id) $($setting.Setting) $($setting.Name)"
                        Value = [ordered]@{ AC = $setting.AC; DC = $setting.DC }; Status = 'Observed' }
                }
                continue records
            }
        }
        [pscustomobject]@{ Key = $entry; Status = $status; Value = $data }
    }
}

$areas = 'Registry','PolicyRegistry','LocalPolicy','Services','KeyWindowsServices','Tasks','OptionalFeatureCim','Features','Capabilities',
    'WindowsApps','ProvisionedApps','DeprovisionMarkers','AdvancedAudit','Firewall','FirewallRules','PrivacyConsent','Locale','SoundEvents','PowerPlans'
$results = @(foreach ($area in $areas) {
    if ($sourceAudit.Coverage.$area -notin 'Read','No records returned' -or
        $referenceAudit.Coverage.$area -notin 'Read','No records returned') {
        [pscustomobject]@{ Area = $area; Setting = ''; Result = 'IncomparableCoverage'; SourceValue = $null; ReferenceValue = $null }
        continue
    }
    $current = @{}
    $clean = @{}
    foreach ($row in (Get-ComparableRecords $area $sourceAudit.Inventory.$area)) { $current[$row.Key] = $row }
    foreach ($row in (Get-ComparableRecords $area $referenceAudit.Inventory.$area)) { $clean[$row.Key] = $row }
    foreach ($id in (@($current.Keys) + @($clean.Keys) | Sort-Object -Unique)) {
        $left = $current[$id]
        $right = $clean[$id]
        $comparison = if (($left -and $left.Status -in 'Redacted','Unavailable') -or
            ($right -and $right.Status -in 'Redacted','Unavailable')) { 'WithheldOrUnavailable' }
        elseif (!$left) { 'OnlyReportedInReference' }
        elseif (!$right) { 'OnlyReportedInSource' }
        elseif ($left.Status -ne $right.Status -or
            (ConvertTo-Json -InputObject $left.Value -Depth 12 -Compress) -cne (ConvertTo-Json -InputObject $right.Value -Depth 12 -Compress)) { 'Different' }
        else { 'Same' }
        [pscustomobject]@{ Area = $area; Setting = $id; Result = $comparison
            SourceValue = $left.Value; ReferenceValue = $right.Value }
    }
})
if ($ReportPath) {
    Save-JsonFile $results ($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ReportPath))
}
$results
