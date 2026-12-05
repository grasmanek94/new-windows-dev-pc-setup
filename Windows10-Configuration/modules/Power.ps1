function Get-PowerSchemeInventory {
    $guid = '[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}'
    foreach ($line in (Invoke-WindowsNative powercfg @('/list'))) {
        if ($line -match $guid) {
            $id = $Matches[0]
            $name = switch ($id) {
                '381b4222-f694-41f0-9685-ff5bb260df2e' { 'Balanced' }
                '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' { 'High performance' }
                'a1841308-3541-4fab-bc81-f71556f20b4a' { 'Power saver' }
                default { 'Custom scheme (label omitted)' }
            }
            [pscustomobject]@{ Id = $id; Name = $name; Active = $line -match '\*\s*$' }
        }
    }
}

function Get-PowerSettingInventory {
    param([string]$Scheme)
    $guid = '[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}'
    $subgroup = $null
    $setting = $null
    foreach ($line in (Invoke-WindowsNative powercfg @('/qh', $Scheme))) {
        if ($line -match "^  \S.*?($guid)\s+\((.*)\)") {
            $subgroup = $Matches[1]; $groupName = $Matches[2]; $setting = $null
        } elseif ($line -match "^    \S.*?($guid)\s+\((.*)\)" -and $subgroup) {
            $setting = [ordered]@{
                Subgroup = $subgroup; GroupName = $groupName; Setting = $Matches[1]; Name = $Matches[2]
                AC = $null; DC = $null
            }
        } elseif ($setting -and $line -match 'Current (AC|DC) Power Setting Index:\s+0x([0-9a-f]+)') {
            $setting[$Matches[1]] = [Convert]::ToUInt32($Matches[2], 16)
            if ($null -ne $setting.AC -and $null -ne $setting.DC) {
                [pscustomobject]$setting
                $setting = $null
            }
        }
    }
}

function Initialize-PowerApi {
    if ('ConfigurationRestore.PowerApi' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace ConfigurationRestore {
    public static class PowerApi {
        // Offsets from SYSTEM_POWER_CAPABILITIES in the Windows 10 SDK.
        [StructLayout(LayoutKind.Explicit, Size = 76)]
        public struct SystemPowerCapabilities {
            [FieldOffset(3)]
            public byte SystemS1;
            [FieldOffset(4)]
            public byte SystemS2;
            [FieldOffset(5)]
            public byte SystemS3;
            [FieldOffset(8)]
            public byte HiberFilePresent;
            [FieldOffset(20)]
            public byte AoAc;
        }

        [DllImport("powrprof.dll", SetLastError = true)]
        private static extern byte GetPwrCapabilities(out SystemPowerCapabilities capabilities);

        public static SystemPowerCapabilities GetCapabilities() {
            SystemPowerCapabilities capabilities;
            if (GetPwrCapabilities(out capabilities) == 0) {
                throw new InvalidOperationException("GetPwrCapabilities failed with Windows error " + Marshal.GetLastWin32Error());
            }
            return capabilities;
        }

        public static bool HasHibernationFile() { return GetCapabilities().HiberFilePresent != 0; }

        [DllImport("powrprof.dll")]
        public static extern uint PowerReadACValueIndex(IntPtr root, ref Guid plan,
            ref Guid group, ref Guid setting, out uint value);
        [DllImport("powrprof.dll")]
        public static extern uint PowerReadDCValueIndex(IntPtr root, ref Guid plan,
            ref Guid group, ref Guid setting, out uint value);
    }
}
'@
}

function Get-TargetSleepModel {
    Initialize-PowerApi
    $capabilities = [ConfigurationRestore.PowerApi]::GetCapabilities()
    if ($capabilities.AoAc) { return 'ModernStandby' }
    if ($capabilities.SystemS3) { return 'S3' }
    if ($capabilities.SystemS2) { return 'S2' }
    if ($capabilities.SystemS1) { return 'S1' }
    'None'
}

function Get-TargetPowerProfile {
    param([bool]$PreferPerformance)
    $schemes = @(Get-PowerSchemeInventory)
    $active = @($schemes | Where-Object Active)
    if ($active.Count -ne 1) { throw 'Unable to identify the active target power plan.' }
    $performance = $null
    $limitation = ''
    if ($PreferPerformance) {
        if ((Get-TargetSleepModel) -eq 'ModernStandby') {
            $limitation = 'Modern Standby uses a Balanced-family plan. Portable settings use the active plan. Select Best performance in the Windows power slider if available.'
        } else {
            $performance = $schemes | Where-Object Name -EQ 'High performance' | Select-Object -First 1
            if (!$performance) {
                $limitation = 'The target does not expose the inbox High performance plan. Portable settings use the active plan.'
            }
        }
    }
    $plan = if ($performance) { $performance } else { $active[0] }
    [pscustomobject]@{ Plan = $plan; Performance = $performance; Limitation = $limitation }
}

function Resolve-PowerItem {
    param($Item, [ref]$Target, [bool]$PreferPerformance)
    $usesTargetPlan = $Item.Kind -eq 'PowerIndex' -and $Item.Plan -eq 'Target'
    $prefersPerformance = $Item.Kind -eq 'ActivePowerPlan' -and $Item.Desired.Value -eq 'HighPerformance'
    if (!$usesTargetPlan -and !$prefersPerformance) { return $Item }

    if (!$Target.Value) { $Target.Value = Get-TargetPowerProfile $PreferPerformance }
    $resolved = $Item.PSObject.Copy()
    if ($usesTargetPlan) {
        $resolved.Plan = $Target.Value.Plan.Id
        $resolved | Add-Member -NotePropertyName TargetDetail -NotePropertyValue "Target plan: $($Target.Value.Plan.Name)."
    } elseif ($Target.Value.Performance) {
        $resolved.Desired = [pscustomobject]@{ Exists = $true; Value = $Target.Value.Performance.Id }
    } else {
        $resolved | Add-Member -NotePropertyName TargetLimitation -NotePropertyValue $Target.Value.Limitation
    }
    $resolved
}

function Update-ActivePowerIndexes {
    param([string[]]$ChangedPlans)
    $active = @(Get-PowerSchemeInventory | Where-Object Active)
    if ($active.Count -ne 1) { throw 'Unable to identify the active power plan.' }
    if ($active[0].Id -in $ChangedPlans) {
        [void](Invoke-WindowsNative powercfg @('/setactive',$active[0].Id))
    }
}

function Get-PowerIndexState {
    param($Item)
    Initialize-PowerApi
    $plan = [guid]$Item.Plan
    $group = [guid]$Item.Group
    $setting = [guid]$Item.Setting
    $value = [uint32]0
    if ($Item.Source -eq 'AC') {
        $result = [ConfigurationRestore.PowerApi]::PowerReadACValueIndex(
            [IntPtr]::Zero, [ref]$plan, [ref]$group, [ref]$setting, [ref]$value)
    } else {
        $result = [ConfigurationRestore.PowerApi]::PowerReadDCValueIndex(
            [IntPtr]::Zero, [ref]$plan, [ref]$group, [ref]$setting, [ref]$value)
    }
    if ($result -in 2,3,50,87,1168) { return [pscustomobject]@{ Exists = $false } }
    if ($result) { throw "PowerReadValueIndex failed with code $result." }
    [pscustomobject]@{ Exists = $true; Value = $value }
}
