function Get-PolicyState {
    param($Item)
    $path = Join-Path $env:SystemRoot "System32\GroupPolicy\$($Item.PolicyScope)\Registry.pol"
    $records = @(Read-RegistryPolicy $path | Where-Object { $_.Key -eq $Item.Key })
    $wide = @($records | Where-Object { $_.Name -match '^\*\*(delvals\.|deletevalues|deletekeys|securekey)$' })
    if ($wide) { throw 'A target policy directive controls this entire key. Review the key in local Group Policy.' }
    $set = @($records | Where-Object Name -EQ $Item.Name)
    $delete = @($records | Where-Object Name -EQ "**del.$($Item.Name)")
    if ($set.Count + $delete.Count -gt 1) { throw 'Conflicting target local policy entries.' }
    if ($delete.Count) { return [pscustomobject]@{ Exists = $true; Delete = $true; Type = 'String'; Value = $delete[0].Value } }
    if ($set.Count) {
        return [pscustomobject]@{ Exists = $true; Delete = $false; Type = $set[0].Type; Value = $set[0].Value }
    }
    [pscustomobject]@{ Exists = $false }
}

function Initialize-GroupPolicyApi {
    if ('ConfigurationRestore.LocalPolicy' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32;
using Microsoft.Win32.SafeHandles;

namespace ConfigurationRestore {
    [ComImport, Guid("EA502723-A23D-11D1-A7D3-0000F87571E3"),
     InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IGroupPolicyObject {
        void New(IntPtr domain, IntPtr display, uint flags);
        void OpenDSGPO(IntPtr path, uint flags);
        void OpenLocalMachineGPO(uint flags);
        void OpenRemoteMachineGPO(IntPtr machine, uint flags);
        void Save([MarshalAs(UnmanagedType.Bool)] bool machine,
            [MarshalAs(UnmanagedType.Bool)] bool add, ref Guid extension, ref Guid editor);
        void Delete();
        void GetName(IntPtr buffer, int length);
        void GetDisplayName(IntPtr buffer, int length);
        void SetDisplayName(IntPtr name);
        void GetPath(IntPtr buffer, int length);
        void GetDSPath(uint section, IntPtr buffer, int length);
        void GetFileSysPath(uint section, IntPtr buffer, int length);
        void GetRegistryKey(uint section, out IntPtr key);
    }

    public static class LocalPolicy {
        public static void Set(bool machine, string key, string name, bool exists,
                bool delete, RegistryValueKind kind, object value, bool keepExtension) {
            Guid clsid = new Guid("EA502722-A23D-11D1-A7D3-0000F87571E3");
            Guid registryExtension = new Guid("35378EAC-683F-11D2-A89A-00C04FBBCFA2");
            Guid registryEditor = new Guid(machine
                ? "D02B1F72-3407-48AE-BA88-E8213C6761F1"
                : "D02B1F73-3407-48AE-BA88-E8213C6761F1");
            IGroupPolicyObject policy = (IGroupPolicyObject)Activator.CreateInstance(Type.GetTypeFromCLSID(clsid));
            try {
                policy.OpenLocalMachineGPO(1);
                IntPtr handle;
                policy.GetRegistryKey(machine ? 2u : 1u, out handle);
                using (SafeRegistryHandle safeHandle = new SafeRegistryHandle(handle, true))
                using (RegistryKey root = RegistryKey.FromHandle(safeHandle))
                using (RegistryKey leaf = exists ? root.CreateSubKey(key) : root.OpenSubKey(key, true)) {
                    if (leaf != null) {
                        leaf.DeleteValue(name, false);
                        leaf.DeleteValue("**del." + name, false);
                        if (exists) leaf.SetValue(delete ? "**del." + name : name, value, kind);
                    }
                }
                policy.Save(machine, keepExtension, ref registryExtension, ref registryEditor);
            } finally { Marshal.ReleaseComObject(policy); }
        }
    }
}
'@
}

function Set-PolicyState {
    param($Item, $State)
    Initialize-GroupPolicyApi
    $path = Join-Path $env:SystemRoot "System32\GroupPolicy\$($Item.PolicyScope)\Registry.pol"
    $other = @(Read-RegistryPolicy $path | Where-Object {
        $_.Key -ne $Item.Key -or $_.Name -notin $Item.Name,"**del.$($Item.Name)"
    })
    $kind = [Microsoft.Win32.RegistryValueKind]::String
    $value = $null
    if ($State.Exists) {
        $kind = [Microsoft.Win32.RegistryValueKind]$State.Type
        $value = Convert-RegistryValue $State
    }
    for ($attempt = 0; $attempt -lt 6; $attempt++) {
        try {
            [ConfigurationRestore.LocalPolicy]::Set(($Item.PolicyScope -eq 'Machine'), $Item.Key, $Item.Name,
                [bool]$State.Exists, [bool]$State.Delete, $kind, $value, ($State.Exists -or $other.Count -gt 0))
            return
        } catch {
            $cause = $_.Exception
            while ($cause.InnerException) { $cause = $cause.InnerException }
            if ($attempt -eq 5 -or $cause.HResult -notin -2147024864,-2147024863) { throw }
            Start-Sleep -Milliseconds (250 * ($attempt + 1))
        }
    }
}
