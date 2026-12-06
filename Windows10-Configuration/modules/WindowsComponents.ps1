function Get-HyperVManagementParentNames {
    'Microsoft-Hyper-V-Tools-All','Microsoft-Hyper-V-All'
}

function Get-HyperVManagementCompanionNames {
    'Microsoft-Hyper-V-Management-Clients','Microsoft-Hyper-V-Services','Microsoft-Hyper-V-Hypervisor','Microsoft-Hyper-V'
}

function Get-OptionalFeatureStates {
    param([string[]]$Names)
    foreach ($name in $Names) {
        $feature = Get-WindowsOptionalFeature -Online -FeatureName $name -ErrorAction Stop
        if ($feature.State -notin 'Enabled','Disabled','DisabledWithPayloadRemoved','EnablePending','DisablePending') {
            throw "The Windows optional feature $name is unavailable."
        }
        [pscustomobject]@{ Name = $name; Value = [string]$feature.State }
    }
}

function Test-ComponentRestartPending {
    param($Item, $State)
    if ($Item.Kind -eq 'Feature') {
        return $State.Value -in 'EnablePending','DisablePending' -or
            [bool](@($State.Parents) + @($State.Companions) | Where-Object Value -In 'EnablePending','DisablePending')
    }
    if ($Item.Kind -eq 'Capability') { return $State.Value -in 'InstallPending','UninstallPending' }
    $false
}

function Get-ComponentState {
    param($Item)
    switch ($Item.Kind) {
        'InboxOneDrive' { Get-InboxOneDriveState }
        'Feature' {
            $feature = Get-WindowsOptionalFeature -Online -FeatureName $Item.Name -ErrorAction Stop
            if ($feature.State -notin 'Enabled','Disabled','DisabledWithPayloadRemoved','EnablePending','DisablePending') {
                return [pscustomobject]@{ Exists = $false }
            }
            $state = [pscustomobject]@{ Exists = $true; Value = [string]$feature.State }
            if ($Item.EnableHyperVManagementParents) {
                $state | Add-Member -NotePropertyName Parents -NotePropertyValue @(Get-OptionalFeatureStates (Get-HyperVManagementParentNames))
                $state | Add-Member -NotePropertyName Companions -NotePropertyValue @(Get-OptionalFeatureStates (Get-HyperVManagementCompanionNames))
            }
            $state
        }
        'Capability' {
            $entry = Get-WindowsCapability -Online -Name $Item.Name -ErrorAction Stop |
                Where-Object Name -EQ $Item.Name | Select-Object -First 1
            if (!$entry -or $entry.State -notin 'Installed','NotPresent','InstallPending','UninstallPending') {
                return [pscustomobject]@{ Exists = $false }
            }
            [pscustomobject]@{ Exists = $true; Value = [string]$entry.State }
        }
        'AppDeprovision' {
            $found = @(Get-AppxProvisionedPackage -Online -ErrorAction Stop | Where-Object DisplayName -EQ $Item.Name |
                Select-Object -ExpandProperty PackageName)
            [pscustomobject]@{ Exists = $true; Value = [bool]$found.Count; Packages = $found }
        }
        'AppCurrentUser' {
            $found = @(Get-AppxPackage -Name $Item.Name -ErrorAction Stop | Where-Object Name -EQ $Item.Name |
                Select-Object -ExpandProperty PackageFullName)
            [pscustomobject]@{ Exists = $true; Value = [bool]$found.Count; Packages = $found }
        }
    }
}

function Set-ComponentState {
    param($Item, $State, $Current, [string]$CapabilitySource)
    switch ($Item.Kind) {
        'InboxOneDrive' {
            if ($State.Value) { throw 'Reinstallation requires the original signed Microsoft OneDrive installer.' }
            Remove-InboxOneDrive $Current
        }
        'Feature' {
            if ($Item.EnableHyperVManagementParents) {
                Set-HyperVManagementFeatureState $Item $State $Current
                return
            }
            if ($State.Value -eq 'Enabled') {
                Enable-WindowsOptionalFeature -Online -FeatureName $Item.Name -NoRestart -ErrorAction Stop | Out-Null
            } elseif ($State.Value -eq 'Disabled') {
                Disable-WindowsOptionalFeature -Online -FeatureName $Item.Name -NoRestart -ErrorAction Stop | Out-Null
            } else { throw 'Restoring removed feature payload is a manual servicing operation.' }
        }
        'Capability' {
            if ($State.Value -eq 'Installed') {
                $sourceOptions = @{}
                if ($CapabilitySource) { $sourceOptions = @{ Source = $CapabilitySource; LimitAccess = $true } }
                Add-WindowsCapability -Online -Name $Item.Name @sourceOptions -ErrorAction Stop | Out-Null
            } else { Remove-WindowsCapability -Online -Name $Item.Name -ErrorAction Stop | Out-Null }
        }
        'AppDeprovision' {
            if ($State.Value) { throw 'App provisioning requires original signed media and any dependencies or licenses.' }
            foreach ($package in $Current.Packages) {
                Remove-AppxProvisionedPackage -Online -PackageName $package -ErrorAction Stop | Out-Null
            }
        }
        'AppCurrentUser' {
            if ($State.Value) { throw 'Reinstallation requires a signed app package, its dependencies, or the Microsoft Store.' }
            foreach ($package in $Current.Packages) {
                Remove-AppxPackage -Package $package -ErrorAction Stop
            }
        }
    }
}

function Set-HyperVManagementFeatureState {
    param($Item, $State, $Current)
    $valid = @($Item.Name) + @(Get-HyperVManagementParentNames) + @(Get-HyperVManagementCompanionNames)
    foreach ($setting in @($State.Parents) + @($State.Companions) | Where-Object { $_ }) {
        if ($setting.Name -notin $valid) { throw 'Unexpected Hyper-V feature in the requested state.' }
    }

    $needsParents = [bool]($Current.Parents | Where-Object Value -NE 'Enabled')
    if ($State.Value -eq 'Enabled' -and ($Current.Value -ne 'Enabled' -or $needsParents)) {
        # DISM enables the required containers and can also enable their default child features.
        Enable-WindowsOptionalFeature -Online -FeatureName $Item.Name -All -NoRestart -ErrorAction Stop | Out-Null
    }
    foreach ($setting in $State.Companions | Where-Object Value -EQ 'Enabled') {
        $live = Get-OptionalFeatureStates $setting.Name
        if ($live.Value -notin 'Enabled','EnablePending') {
            Enable-WindowsOptionalFeature -Online -FeatureName $setting.Name -All -NoRestart -ErrorAction Stop | Out-Null
        }
    }
    $toDisable = @($State.Companions | Where-Object Value -EQ 'Disabled' | ForEach-Object Name)
    if ($State.Value -eq 'Disabled') { $toDisable += $Item.Name }
    $toDisable += @($State.Parents | Where-Object Value -EQ 'Disabled' | ForEach-Object Name)
    foreach ($name in $toDisable) {
        $live = Get-OptionalFeatureStates $name
        if ($live.Value -in 'Enabled','EnablePending') {
            Disable-WindowsOptionalFeature -Online -FeatureName $name -NoRestart -ErrorAction Stop | Out-Null
        }
    }
}

function Get-InboxOneDriveState {
    $installationRoots = [ordered]@{
        User = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Microsoft\OneDrive'
        Machine = Join-Path $env:ProgramFiles 'Microsoft OneDrive'
        Machine32 = Join-Path ${env:ProgramFiles(x86)} 'Microsoft OneDrive'
    }
    $installations = @(foreach ($scope in $installationRoots.Keys) {
        $root = $installationRoots[$scope]
        if (Test-Path -LiteralPath (Join-Path $root 'OneDrive.exe') -PathType Leaf) {
            [pscustomobject]@{ Scope = $scope; Root = $root }
        }
    })
    [pscustomobject]@{ Exists = $true; Value = $installations.Count -gt 0; Installations = $installations }
}

function Remove-InboxOneDrive {
    param($Current)
    foreach ($installation in $Current.Installations) {
        $candidates = @(
            (Join-Path $installation.Root 'Update\OneDriveSetup.exe')
            (Join-Path $installation.Root 'OneDriveSetup.exe')
            (Join-Path $env:SystemRoot 'SysWOW64\OneDriveSetup.exe')
            (Join-Path $env:SystemRoot 'System32\OneDriveSetup.exe')
        )
        $installer = $candidates | Where-Object {
            if (!(Test-Path -LiteralPath $_ -PathType Leaf)) { return $false }
            $signature = Get-AuthenticodeSignature -LiteralPath $_
            $signature.Status -eq 'Valid' -and $signature.SignerCertificate.Subject -match '(?:^|, )O=Microsoft Corporation(?:,|$)'
        } | Select-Object -First 1
        if (!$installer) { throw 'No signed Microsoft OneDrive uninstaller is available on the target.' }
        $arguments = if ($installation.Scope -eq 'User') { '/uninstall' } else { '/uninstall /allusers' }
        $process = Start-Process -FilePath $installer -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru
        if ($process.ExitCode -notin 0,3010) { throw "OneDrive uninstall returned exit code $($process.ExitCode)." }
    }
}
