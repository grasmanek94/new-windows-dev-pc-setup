function Select-AuditValue {
    param([string]$Category, [string]$Key, [string]$Name, $State)
    if (!$State.Exists) { return }
    $result = [ordered]@{ Type = $State.Type; Data = $null; Redacted = $false }
    switch ($State.Type) {
        { $_ -in 'DWord','QWord' } { $result.Data = $State.Value }
        'Binary' {
            if ($Name -in 'UserPreferencesMask','AccentPalette' -and @($State.Value).Count -le 32) {
                $result.Data = @($State.Value)
            } else { $result.Redacted = $true }
        }
        'String' {
            $value = [string]$State.Value
            if ($value -match '^(-?\d+( \d+){0,3}|[a-fA-F0-9]{8}|yes|no|true|false|on|off|warn|block|allow|deny|prompt|default|english|\.Default|\.None|\.Current|\.Modified)$' -or
                ($Category -eq 'Input' -and $Name -match '^(LocaleName|sShortDate|sLongDate|sShortTime|sTimeFormat|sDecimal|sThousand|sList)$' -and $value -match '^[\p{L}\p{N}\p{P}\p{Zs}]{0,40}$') -or
                ($Category -eq 'Performance' -and $Name -in 'Scheduling Category','SFIO Priority' -and $value -match '^(Low|Medium|High|Idle|Normal)$') -or
                ($Category -eq 'WindowsUpdate' -and $Name -in 'ProductVersion','TargetReleaseVersionInfo' -and $value -match '^(Windows (10|11)|[0-9]{2}H[12])$') -or
                ($Category -eq 'Audio' -and $Key -eq 'AppEvents\Schemes' -and $value -eq 'No Sounds') -or
                ($Category -eq 'Edge' -and $Name -in 'NewTabPageLocation','HomepageLocation' -and $value -match '^(about:blank|edge://newtab/?)$')) {
                $result.Data = $value
            } elseif ($value.Length -eq 0) { $result.Data = '' }
            else { $result.Redacted = $true }
        }
        default { $result.Redacted = $true }
    }
    if ($Key -match 'CredentialsDelegation\\|DeviceInstall\\Restrictions\\(DenyDeviceIDs|DenyInstanceIDs|DeniedPolicy)') {
        $result.Redacted = $true; $result.Data = $null
    }
    [pscustomobject]$result
}

function Get-SelectedRegistry {
    $seen = @{}
    foreach ($line in (Get-Content -LiteralPath "$PSScriptRoot\RegistryInventory.txt")) {
        if ($line -match '^\s*(#|$)') { continue }
        $category,$hive,$key,$names = $line.Split('|')
        $path = if ($hive -eq 'HKU') { "Registry::HKEY_USERS\$key" } else { "${hive}:\$key" }
        if ($names -eq '*') {
            if (!(Test-Path -LiteralPath $path)) { continue }
            $handle = Get-Item -LiteralPath $path
            try { $names = $handle.GetValueNames() -join ',' } finally { $handle.Dispose() }
        }
        foreach ($name in $names.Split(',')) {
            if ($name -notmatch '^[a-z0-9_. ()-]{1,85}$') { continue }
            $name = $name -replace '^\(Default\)$',''
            $id = "$hive|$key|$name"
            if ($seen.ContainsKey($id)) { continue }
            $seen[$id] = $true
            try { $state = Get-RegistryState $path $name }
            catch {
                [pscustomobject]@{ Category = $category; Hive = $hive; Key = $key; Name = $name; Status = 'Unavailable' }
                continue
            }
            if (!$state.Exists) { continue }
            $audit = Select-AuditValue $category $key $name $state
            [pscustomobject]@{
                Category = $category; Hive = $hive; Key = $key; Name = $name; Type = $audit.Type
                Data = $audit.Data; Status = if ($audit.Redacted) { 'Redacted' } else { 'Observed' }
            }
        }
    }
}

function Get-PolicyCategory {
    param([string]$Key, [string]$Name)
    switch -Regex ($Key) {
        '\\(Windows Defender(?: Security Center)?|Biometrics|FVE|CredentialsDelegation|Security Center|Attachments|SystemCertificates|LanmanWorkstation|Lsa)(\\|$)' { return 'Security' }
        '\\(WindowsUpdate|DeliveryOptimization)(\\|$)' { return 'WindowsUpdate' }
        '\\(Edge|MicrosoftEdge|Internet Explorer|Ext)(\\|$)' { return 'Edge' }
        '\\DeviceInstall\\Restrictions' { return 'Hardware' }
        '\\(InputPersonalization|SQMClient|Windows Search|DataCollection|CloudContent|AppPrivacy|OneDrive|LocationAndSensors|WindowsStore|AdvertisingInfo|SettingSync|OOBE)(\\|$)' { return 'Privacy' }
        '\\(HomeGroup|Peernet|TCPIP|DNSClient|Network Connections|WindowsFirewall)(\\|$)' { return 'Network' }
        '\\(GameDVR|Audio)(\\|$)' { return 'Audio' }
        '\\(Personalization|Windows Feeds|EdgeUI)(\\|$)' { return 'Personalization' }
        '\\Explorer(\\|$)' { return 'Explorer' }
        '\\FileSystem(\\|$)' { return 'Performance' }
    }
    if ($Name -match 'SmartScreen|DisableCAD|ConnectedUser|EnableLUA|ConsentPrompt') { return 'Security' }
    'GroupPolicy'
}

function Test-WindowsPolicyKey {
    param([string]$Key)
    $Key -match '^(Software\\Policies\\Microsoft\\(Windows(?: NT| Defender(?: Security Center)?|Store)?|Windows Advanced Threat Protection|Edge(?:Update)?|MicrosoftAccount|MicrosoftEdge|Biometrics|Cryptography|FVE|InputPersonalization|Internet Explorer|PeerDist|Peernet|PreviousVersions|SQMClient|SystemCertificates|TPM)(\\|$)|Software\\Microsoft\\Windows\\CurrentVersion\\Policies(\\|$)|System\\CurrentControlSet\\(Control|Services)(\\|$))'
}

function Get-LocalPolicyInventory {
    foreach ($scope in 'Machine','User') {
        $hive = if ($scope -eq 'Machine') { 'HKLM' } else { 'HKCU' }
        $path = Join-Path $env:SystemRoot "System32\GroupPolicy\$scope\Registry.pol"
        $excluded = 0
        foreach ($record in (Read-RegistryPolicy $path)) {
            if (!(Test-WindowsPolicyKey $record.Key) -or $record.Name -notmatch '^[a-z0-9_. ()*\-]{0,100}$' -or
                $record.Key -notmatch '^[A-Za-z0-9_. (){}\\-]{1,165}$' -or
                $record.Key -match '\{[0-9a-f-]{36}\}|\\S-1-') { $excluded++; continue }
            $category = Get-PolicyCategory $record.Key $record.Name
            if ($record.Name -match '^\*\*del\.([a-z0-9_. -]+)$') {
                $actual = Get-RegistryState "${hive}:\$($record.Key)" $Matches[1]
                [pscustomobject]@{ Scope = $scope; Category = $category; Key = $record.Key; Name = $record.Name
                    Type = $record.Type; Status = 'DeleteDirective'; EffectivePresent = $actual.Exists }
                continue
            }
            $audit = Select-AuditValue $category $record.Key $record.Name ([pscustomobject]@{
                Exists = $true; Type = $record.Type; Value = $record.Value
            })
            $effective = Get-RegistryState "${hive}:\$($record.Key)" $record.Name
            $match = $effective.Exists -and $effective.Type -eq $record.Type -and
                (ConvertTo-Json -InputObject $effective.Value -Compress) -ceq (ConvertTo-Json -InputObject $record.Value -Compress)
            [pscustomobject]@{ Scope = $scope; Category = $category; Key = $record.Key; Name = $record.Name
                Type = $record.Type; Data = $audit.Data; Status = if ($audit.Redacted) { 'Redacted' } else { 'Observed' }
                EffectivePresent = $effective.Exists; EffectiveMatches = $match }
        }
        if ($excluded) { [pscustomobject]@{ Scope = $scope; ExcludedRecords = $excluded } }
    }
}

function Get-WindowsPolicyRegistry {
    foreach ($hive in 'HKLM','HKCU') {
        foreach ($relative in 'Software\Policies\Microsoft','Software\Microsoft\Windows\CurrentVersion\Policies') {
            $root = "${hive}:\$relative"
            if (!(Test-Path -LiteralPath $root)) { continue }
            $queue = New-Object 'Collections.Generic.Queue[string]'
            $queue.Enqueue($relative)
            while ($queue.Count) {
                $key = $queue.Dequeue()
                $path = "${hive}:\$key"
                $handle = Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
                if (!$handle) { continue }
                try {
                    foreach ($child in $handle.GetSubKeyNames()) {
                        $sub = "$key\$child"
                        if ($child -match '^[a-z0-9_ .()-]{1,70}$' -and (Test-WindowsPolicyKey $sub)) { $queue.Enqueue($sub) }
                    }
                    if (!(Test-WindowsPolicyKey $key)) { continue }
                    foreach ($name in $handle.GetValueNames()) {
                        if ($name -notmatch '^[a-z0-9_. ()-]{1,90}$') { continue }
                        $category = Get-PolicyCategory $key $name
                        $state = Get-RegistryState $path $name
                        $audit = Select-AuditValue $category $key $name $state
                        [pscustomobject]@{ Hive = $hive; Category = $category; Key = $key; Name = $name
                            Type = $audit.Type; Data = $audit.Data; Status = if ($audit.Redacted) { 'Redacted' } else { 'Observed' } }
                    }
                } finally { $handle.Dispose() }
            }
        }
    }
}

function Get-PolicyTemplateInventory {
    param([object[]]$Records)
    $target = @{}
    foreach ($record in $Records) {
        if ($record.Key -and $record.Name) {
            $name = $record.Name -replace '^\*\*del\.',''
            $target["$($record.Key)|$name"] = $true
        }
    }
    $root = Join-Path $env:SystemRoot 'PolicyDefinitions'
    $matched = @{}
    foreach ($file in (Get-ChildItem -LiteralPath $root -Filter '*.admx' -File)) {
        try {
            [xml]$template = Get-Content -LiteralPath $file.FullName -Raw
            $references = @(foreach ($policy in ($template.SelectNodes("//*[local-name()='policy']"))) {
                foreach ($element in (@($policy) + @($policy.SelectNodes(".//*[@valueName]")))) {
                    $key = $element.GetAttribute('key')
                    if (!$key) { $key = $policy.GetAttribute('key') }
                    $name = $element.GetAttribute('valueName')
                    $id = "$key|$name"
                    if ($key -and $name -and $target.ContainsKey($id) -and !$matched.ContainsKey($id)) {
                        $matched[$id] = $true
                        [pscustomobject]@{ Key = $key; Name = $name; Policy = $policy }
                    }
                }
            })
            if (!$references) { continue }
            $text = @{}
            $resourcePath = Join-Path $root "en-US\$($file.BaseName).adml"
            if (Test-Path -LiteralPath $resourcePath) {
                [xml]$resources = Get-Content -LiteralPath $resourcePath -Raw
                foreach ($string in $resources.SelectNodes("//*[local-name()='string']")) {
                    $text[$string.GetAttribute('id')] = $string.InnerText
                }
            }
            foreach ($reference in $references) {
                $policy = $reference.Policy
                $label = $policy.GetAttribute('displayName') -replace '^\$\(string\.(.*)\)$','$1'
                [pscustomobject]@{ Key = $reference.Key; Name = $reference.Name; Template = $file.Name
                    Policy = $policy.GetAttribute('name'); Title = $text[$label]; Class = $policy.GetAttribute('class') }
            }
        } catch { continue }
    }
}

function Get-WindowsServiceInventory {
    $root = 'HKLM:\SYSTEM\CurrentControlSet\Services'
    $seen = @{}
    $unreadable = 0
    foreach ($service in @(Get-Service -ErrorAction SilentlyContinue)) {
        $seen[$service.Name] = [string]$service.Status
    }
    foreach ($key in (Get-ChildItem -LiteralPath $root)) {
        $name = $key.PSChildName
        if ($name -notmatch '^[a-z0-9_.-]{1,80}$' -or $name -match '_[0-9a-f]{4,}$') { continue }
        try {
        $type = $key.GetValue('Type')
        if (!$type -or ($type -band 0x30) -eq 0) { continue }
        $image = $key.GetValue('ImagePath', '', 'DoNotExpandEnvironmentNames')
        $image = [Environment]::ExpandEnvironmentVariables($image)
        if ($image -notmatch '^"?([^"]*?\.exe)(?:"|\s|$)') { continue }
        $file = $Matches[1]
        if (!$file.StartsWith("$env:SystemRoot\System32\", 'OrdinalIgnoreCase')) { continue }
        if ([IO.Path]::GetFileName($file) -ieq 'svchost.exe') {
            $parameters = $key.OpenSubKey('Parameters')
            if (!$parameters) { continue }
            try { $file = [Environment]::ExpandEnvironmentVariables($parameters.GetValue('ServiceDll','')) }
            finally { $parameters.Dispose() }
            if (!$file.StartsWith("$env:SystemRoot\System32\", 'OrdinalIgnoreCase')) { continue }
        }
        $entry = Get-Item -LiteralPath $file -ErrorAction SilentlyContinue
        if (!$entry -or $entry.VersionInfo.CompanyName -notmatch 'Microsoft' -or $entry.VersionInfo.ProductName -notmatch 'Windows') { continue }
        [pscustomobject]@{ Name = $name; Start = $key.GetValue('Start'); Delayed = $key.GetValue('DelayedAutostart',0)
            Type = $type; State = $seen[$name]; HasTriggers = Test-Path -LiteralPath "$root\$name\TriggerInfo" }
        } catch { $unreadable++ }
    }
    if ($unreadable) { [pscustomobject]@{ UnreadableEntries = $unreadable } }
}

function Get-WindowsTaskInventory {
    $service = New-Object -ComObject 'Schedule.Service'
    $service.Connect()
    $queue = New-Object 'Collections.Generic.Queue[string]'
    $queue.Enqueue('\Microsoft\Windows')
    while ($queue.Count) {
        $path = $queue.Dequeue()
        try {
            $folder = $service.GetFolder($path)
            foreach ($child in $folder.GetFolders(0)) {
                if ($child.Name -match '^[a-z0-9 _.-]{1,65}$') { $queue.Enqueue($child.Path) }
            }
            foreach ($task in $folder.GetTasks(1)) {
                if ($task.Name -notmatch '^[a-z0-9 _.()&-]{1,90}$' -or $task.Name -match '(S-1-5|User_Feed_Synchronization|_\d{5,})') { continue }
                [pscustomobject]@{ Path = $task.Path; Enabled = [bool]$task.Enabled; State = [int]$task.State }
            }
        } catch { [pscustomobject]@{ Folder = $path; Status = 'Unreadable' } }
    }
}

function Get-KeyWindowsServiceInventory {
    foreach ($name in 'WinDefend','WdNisSvc','Sense','wscsvc','SecurityHealthService','wuauserv','WaaSMedicSvc',
            'UsoSvc','DoSvc','WSearch','wlidsvc','VaultSvc','TokenBroker','OneSyncSvc') {
        $state = Get-RegistryState "HKLM:\SYSTEM\CurrentControlSet\Services\$name" 'Start'
        if ($state.Exists) {
            $status = Get-Service -Name $name -ErrorAction SilentlyContinue
            [pscustomobject]@{ Name = $name; Start = $state.Value; Status = [string]$status.Status }
        }
    }
}

function Get-WindowsServicingInventory {
    param([string]$Area)
    $scratch = Join-Path $PSScriptRoot "..\audit\.scratch-$([guid]::NewGuid().ToString('N'))"
    [void](New-Item -Path $scratch -ItemType Directory)
    $log = Join-Path $scratch 'dism.log'
    $args = @{ Online = $true; LogPath = $log; ScratchDirectory = $scratch; ErrorAction = 'Stop' }
    try {
        switch ($Area) {
            'Features' { Get-WindowsOptionalFeature @args | Select-Object FeatureName,@{n='State';e={[string]$_.State}} }
            'Capabilities' { Get-WindowsCapability @args | Select-Object Name,@{n='State';e={[string]$_.State}} }
            'ProvisionedApps' { Get-AppxProvisionedPackage @args | Where-Object {
                $_.DisplayName -match '^(Microsoft\.|Windows\.|MicrosoftWindows\.|MicrosoftCorporationII\.)[A-Za-z0-9._]+$' } |
                Select-Object DisplayName,Version }
        }
    } finally {
        # Delete only the transient log files produced in our newly created workspace directory.
        Get-ChildItem -LiteralPath $scratch -File -Force -ErrorAction SilentlyContinue |
            Remove-Item -Force -ErrorAction SilentlyContinue
        if (!(Get-ChildItem -LiteralPath $scratch -Force -ErrorAction SilentlyContinue)) {
            Remove-Item -LiteralPath $scratch -ErrorAction SilentlyContinue
        }
    }
}

function Get-WindowsConsentInventory {
    $caps = 'appDiagnostics','appointments','bluetoothSync','broadFileSystemAccess','chat','contacts','documentsLibrary',
        'email','graphicsCaptureProgrammatic','location','microphone','phoneCall','phoneCallHistory','picturesLibrary',
        'radios','sensors.custom','userAccountInformation','userDataTasks','userNotificationListener','videosLibrary','webcam'
    foreach ($hive in 'HKLM','HKCU') {
        foreach ($cap in $caps) {
            $path = "${hive}:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\$cap"
            $state = Get-RegistryState $path 'Value'
            if ($state.Exists -and $state.Value -in 'Allow','Deny','Prompt') {
                [pscustomobject]@{ Hive = $hive; Capability = $cap; Value = $state.Value }
            }
            if ($hive -ne 'HKCU' -or !(Test-Path -LiteralPath $path)) { continue }
            foreach ($child in (Get-ChildItem -LiteralPath $path | ForEach-Object PSChildName)) {
                if ($child -notmatch '^(Microsoft\.|MicrosoftWindows\.|windows\.)[A-Za-z0-9._]+_(8wekyb3d8bbwe|cw5n1h2txyewy)$') { continue }
                $app = Get-RegistryState "$path\$child" 'Value'
                if ($app.Exists -and $app.Value -in 'Allow','Deny','Prompt') {
                    [pscustomobject]@{ Hive = $hive; Capability = $cap; App = $child; Value = $app.Value }
                }
            }
        }
    }
}

function Get-WindowsSoundInventory {
    $root = 'HKCU:\AppEvents\Schemes\Apps'
    $media = Join-Path $env:SystemRoot 'Media'
    foreach ($app in '.Default','Explorer') {
        if (!(Test-Path "$root\$app")) { continue }
        foreach ($item in (Get-ChildItem -LiteralPath "$root\$app")) {
            if ($item.PSChildName -notmatch '^[A-Za-z0-9._]{1,65}$') { continue }
            foreach ($scheme in '.Current','.Default') {
                $state = Get-RegistryState "$root\$app\$($item.PSChildName)\$scheme" ''
                if (!$state.Exists) { continue }
                $expanded = [Environment]::ExpandEnvironmentVariables([string]$state.Value)
                $wave = [IO.Path]::GetFileName($expanded)
                $kind = if (!$expanded) { 'Silent' } elseif (
                    [IO.Path]::GetDirectoryName($expanded) -eq $media -and $wave -match '^(Windows [A-Za-z0-9 _.-]+|Alarm[0-9]{2}|Ring[0-9]{2})\.wav$') {
                    'WindowsMedia'
                } else { 'CustomAsset' }
                [pscustomobject]@{ App = $app; Event = $item.PSChildName; Scheme = $scheme; Kind = $kind; Type = $state.Type
                    File = if ($kind -eq 'WindowsMedia') { $wave } else { $null } }
            }
        }
    }
}

function Get-WindowsAssociationInventory {
    foreach ($name in '.txt','.pdf','.htm','.html','.jpg','.jpeg','.png','.bmp','.gif','.mp3','.mp4','.wav','.zip','.xml','.csv','.json','http','https','mailto') {
        $path = if ($name.StartsWith('.')) {
            "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\$name\UserChoice"
        } else { "HKCU:\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\$name\UserChoice" }
        $state = Get-RegistryState $path 'ProgId'
        $prog = $state.Value
        [pscustomobject]@{ Association = $name; UserChoicePresent = $state.Exists
            Handler = if (!$state.Exists) { 'System fallback' } elseif (
                $prog -match '^(AppX[a-z0-9]+|MSEdgeHTM|htmlfile|txtfile|Windows\.[a-z0-9]+|CompressedFolder|WMP[0-9]+\.[a-z0-9]+)$') {
                $prog
            } else { 'External or unclassified handler' } }
    }
}

function Get-WindowsShellInventory {
    foreach ($hive in 'HKLM','HKCU') {
        foreach ($relative in 'Software\Microsoft\Windows\CurrentVersion\Run','Software\Microsoft\Windows\CurrentVersion\RunOnce',
                'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run',
                'Software\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked',
                'Software\Microsoft\Windows\CurrentVersion\Shell Extensions\Approved',
                'Software\Classes\Directory\Background\shellex\ContextMenuHandlers',
                'Software\Classes\*\shellex\ContextMenuHandlers') {
            $keys = @(Get-Item -LiteralPath "${hive}:\$relative" -ErrorAction SilentlyContinue)
            foreach ($key in $keys) {
                try { [pscustomobject]@{ Hive = $hive; Key = $relative; Values = $key.ValueCount; Subkeys = $key.SubKeyCount } }
                finally { $key.Dispose() }
            }
        }
    }
    foreach ($folder in 'Startup','CommonStartup') {
        $path = [Environment]::GetFolderPath($folder)
        if ($path -and (Test-Path -LiteralPath $path)) {
            [pscustomobject]@{ Folder = $folder; Count = @(Get-ChildItem -LiteralPath $path -File -Force).Count }
        }
    }
}
