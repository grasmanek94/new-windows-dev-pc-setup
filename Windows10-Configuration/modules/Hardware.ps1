function Test-PowerHardwareClass {
    param([string]$Class)
    if (!$script:PowerHardware) { $script:PowerHardware = @{} }
    if (!$script:PowerHardware.ContainsKey($Class)) {
        try {
            $script:PowerHardware[$Class] = switch ($Class) {
                'HDD' { [bool](Get-PhysicalDisk -ErrorAction Stop | Where-Object MediaType -EQ 'HDD') }
                'Processor' { [bool](Get-CimInstance Win32_Processor -Property NumberOfCores -ErrorAction Stop) }
                'PCIe' { [bool](Get-PnpDevice -PresentOnly -ErrorAction Stop | Where-Object InstanceId -Like 'PCI\*') }
                'USB' { [bool](Get-PnpDevice -PresentOnly -Class USB -ErrorAction Stop) }
                default { $false }
            }
        } catch { $script:PowerHardware[$Class] = $false }
    }
    $script:PowerHardware[$Class]
}

function Get-WakePolicyState {
    $sleep = Get-TargetSleepModel
    if ($sleep -eq 'None') {
        return [pscustomobject]@{ Exists = $false; NotApplicable = $true; Detail = 'Windows reports no standby state on this target.' }
    }
    $armed = @(Get-WakeDeviceNames 'wake_armed')
    $programmable = @(Get-WakeDeviceNames 'wake_programmable')
    $present = @(Get-PnpDevice -PresentOnly -ErrorAction Stop)
    $keyboards = @($present | Where-Object Class -EQ 'Keyboard')
    $controls = @{}
    $keyboardNames = @(foreach ($name in @($armed + $programmable | Sort-Object -Unique)) {
        $devices = @($present | Where-Object FriendlyName -EQ $name)
        if ($name -match ' \(\d{3}\)$') {
            # Numbered powercfg aliases can identify a class, but cannot prove a device instance.
            $baseName = $name -replace ' \(\d{3}\)$'
            $devices = @($present | Where-Object { $_.FriendlyName -in $name,$baseName })
        }
        $isKeyboard = $devices.Count -gt 0 -and @($devices | Where-Object Class -NE 'Keyboard').Count -eq 0
        if ($isKeyboard) { $name }
        if ($devices.Count -ne 1 -or $devices[0].FriendlyName -ne $name -or
            @($programmable | Where-Object { $_ -eq $name }).Count -ne 1 -or
            @($armed | Where-Object { $_ -eq $name }).Count -gt 1 -or
            $devices[0].Class -notin 'Keyboard','Mouse','Net') { continue }
        if ($devices[0].Class -eq 'Mouse') {
            $container = Get-WakeDeviceContainer $devices[0].InstanceId
            $keyboardContainers = @(foreach ($keyboard in $keyboards) {
                Get-WakeDeviceContainer $keyboard.InstanceId
            })
            if (!$container -or $keyboardContainers.Count -ne $keyboards.Count -or $container -in $keyboardContainers) { continue }
        }
        $controls[$name] = $devices[0].InstanceId
    })
    $supportedKeyboards = $keyboardNames
    if ($sleep -ne 'ModernStandby') {
        $wakeCapable = @(Get-WakeDeviceNames ('wake_from_{0}_supported' -f $sleep))
        $supportedKeyboards = @($keyboardNames | Where-Object { $_ -in $wakeCapable })
    }
    $armedKeyboards = @($armed | Where-Object { $_ -in $supportedKeyboards })
    $other = @($armed | Where-Object { $_ -notin $keyboardNames })
    $keyboardToEnable = $null
    $detail = ''
    if (!$armedKeyboards) {
        $candidates = @($supportedKeyboards | Where-Object { $_ -in $programmable -and $controls.ContainsKey($_) -and $_ -notin $armed })
        if ($candidates.Count -eq 1) { $keyboardToEnable = $candidates[0] }
        else { $detail = 'Arm a working target keyboard for wake first. Setup could not identify a single programmable keyboard for the target sleep state.' }
    }
    if (!$detail -and @($other | Where-Object { !$controls.ContainsKey($_) }).Count) {
        $detail = 'An armed device is ambiguous, shared with a keyboard, or lacks a supported independent wake control. Review wake settings in Device Manager.'
    }
    $limitation = if ($sleep -eq 'ModernStandby') {
        'Verified scope: Windows-programmable devices. Modern Standby can also wake through firmware and system events.'
    }
    [pscustomobject]@{
        Exists = $true; Value = $armedKeyboards.Count -gt 0 -and $other.Count -eq 0
        Armed = $armed; Keyboards = $armedKeyboards; Others = $other; Controls = [pscustomobject]$controls
        KeyboardToEnable = $keyboardToEnable; Detail = $detail; Limitation = $limitation
    }
}

function Get-WakeDeviceNames {
    param([string]$Query)
    Invoke-WindowsNative powercfg @('/devicequery',$Query) |
        ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -ne 'NONE' }
}

function Get-WakeDeviceContainer {
    param([string]$InstanceId)
    $property = Get-PnpDeviceProperty -InstanceId $InstanceId -KeyName 'DEVPKEY_Device_ContainerId' -ErrorAction SilentlyContinue
    if ($property.Data -and $property.Data -ne [guid]::Empty) { [string]$property.Data }
}

function Get-DesiredWakePolicyState {
    param($Current)
    if (!$Current.Exists -or $Current.Detail) { return [pscustomobject]@{ Exists = $true; Value = $true } }
    $armed = @($Current.Armed | Where-Object { $_ -notin $Current.Others })
    $keyboards = @($Current.Keyboards)
    if ($Current.KeyboardToEnable) {
        $armed += $Current.KeyboardToEnable
        $keyboards += $Current.KeyboardToEnable
    }
    [pscustomobject]@{ Exists = $true; Value = $true; Armed = $armed; Keyboards = $keyboards }
}

function Test-PartialWakeChange {
    param($Current, $Before, $Expected)
    if (!$Current.Exists) { return $false }
    if (!$Before.PSObject.Properties['Armed']) {
        return @($Current.Others | Where-Object { $_ -notin $Before.Others }).Count -eq 0
    }
    $permitted = @($Before.Armed) + @($Expected.Armed)
    $unchanged = @($Before.Armed | Where-Object { $_ -in $Expected.Armed })
    return @($Current.Armed | Where-Object { $_ -notin $permitted }).Count -eq 0 -and
        @($unchanged | Where-Object { $_ -notin $Current.Armed }).Count -eq 0
}

function Set-WakePolicyState {
    param($State, $Current, $Original = $Current)
    if (!$Current.Exists) { throw 'Target standby capabilities changed.' }
    if (!$State.PSObject.Properties['Armed']) {
        # Earlier journals recorded the non-keyboard devices to rearm.
        $enable = @($State.Others | Where-Object { $_ -notin $Current.Others })
        foreach ($device in $enable) {
            if (!$Current.Controls.PSObject.Properties[$device]) { throw 'An original wake device is no longer uniquely identifiable.' }
        }
        foreach ($device in $enable) {
            [void](Invoke-WindowsNative powercfg @('/deviceenableawake', $device))
        }
        return
    }
    $enable = @($State.Armed | Where-Object { $_ -notin $Current.Armed })
    $disable = @($Current.Armed | Where-Object { $_ -notin $State.Armed })
    foreach ($device in @($enable + $disable)) {
        $liveId = $Current.Controls.PSObject.Properties[$device].Value
        if (!$liveId -or $liveId -ne $Original.Controls.PSObject.Properties[$device].Value) {
            throw 'The target wake device is no longer uniquely identifiable.'
        }
    }
    foreach ($device in $enable) {
        [void](Invoke-WindowsNative powercfg @('/deviceenableawake', $device))
    }
    if ($State.Value -and $disable.Count) {
        $armed = @(Get-WakeDeviceNames 'wake_armed')
        if (!@($State.Keyboards | Where-Object { $_ -in $armed }).Count) {
            throw 'No target keyboard was confirmed armed. Other wake devices were preserved.'
        }
    }
    foreach ($device in $disable) {
        [void](Invoke-WindowsNative powercfg @('/devicedisablewake', $device))
    }
}
