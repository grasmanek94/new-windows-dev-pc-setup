function Assert-WindowsPowerShell {
    if ($PSVersionTable.PSEdition -ne 'Desktop' -or ![Environment]::Is64BitProcess) {
        throw 'Use 64-bit Windows PowerShell 5.1 for Windows configuration providers.'
    }
}

function Get-WindowsIdentity {
    $nt = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    [pscustomobject]@{
        Product = $nt.ProductName
        Edition = $nt.EditionID
        Release = $nt.DisplayVersion
        Build = [int]$nt.CurrentBuild
        Revision = [int]$nt.UBR
        Architecture = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
    }
}

function Test-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        ([Security.Principal.WindowsPrincipal]$identity).IsInRole(
            [Security.Principal.WindowsBuiltInRole]::Administrator)
    } finally { $identity.Dispose() }
}

function Get-RegistryState {
    param([string]$Path, [string]$Name)
    try { $key = Get-Item -LiteralPath $Path -ErrorAction Stop }
    catch [System.Management.Automation.ItemNotFoundException] {
        return [pscustomobject]@{ Exists = $false }
    }
    try {
        if ($key.GetValueNames() -notcontains $Name) {
            return [pscustomobject]@{ Exists = $false }
        }
        $type = $key.GetValueKind($Name).ToString()
        $value = $key.GetValue($Name, $null, 'DoNotExpandEnvironmentNames')
        # Decimal strings preserve all QWORD bits through Windows PowerShell JSON.
        if ($type -eq 'QWord') { $value = $value.ToString([Globalization.CultureInfo]::InvariantCulture) }
        [pscustomobject]@{ Exists = $true; Type = $type; Value = $value }
    } finally { $key.Dispose() }
}

function Read-RegistryPolicy {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $stream = [IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
    $reader = New-Object IO.BinaryReader($stream, [Text.Encoding]::Unicode)
    try {
        if ($reader.ReadUInt32() -ne 0x67655250 -or $reader.ReadUInt32() -ne 1) {
            throw 'Unexpected Registry.pol header.'
        }
        while ($stream.Position -lt $stream.Length) {
            if ($reader.ReadUInt16() -ne 91) { throw 'Expected a Registry.pol opening bracket.' }
            $fields = @(for ($i = 0; $i -lt 2; $i++) {
                $field = New-Object Text.StringBuilder
                while (($character = $reader.ReadUInt16()) -ne 59) {
                    if ($character) { [void]$field.Append([char]$character) }
                }
                $field.ToString()
            })
            $number = $reader.ReadUInt32()
            if ($reader.ReadUInt16() -ne 59) { throw 'Expected the type delimiter.' }
            $length = $reader.ReadUInt32()
            if ($reader.ReadUInt16() -ne 59 -or $length -gt ($stream.Length - $stream.Position - 2)) {
                throw 'Invalid Registry.pol data length.'
            }
            $bytes = $reader.ReadBytes([int]$length)
            if ($reader.ReadUInt16() -ne 93) { throw 'Expected a Registry.pol closing bracket.' }
            $type = switch ($number) {
                1 { 'String' }; 2 { 'ExpandString' }; 3 { 'Binary' }; 4 { 'DWord' }
                7 { 'MultiString' }; 11 { 'QWord' }; default { 'Unsupported' }
            }
            $value = switch ($type) {
                { $_ -in 'String','ExpandString' } { [Text.Encoding]::Unicode.GetString($bytes).TrimEnd([char]0) }
                'DWord' { if ($length -eq 4) { [BitConverter]::ToInt32($bytes, 0) } }
                'QWord' { if ($length -eq 8) { [BitConverter]::ToInt64($bytes, 0).ToString([Globalization.CultureInfo]::InvariantCulture) } }
                'MultiString' { [Text.Encoding]::Unicode.GetString($bytes).TrimEnd([char]0).Split([char]0) }
                'Binary' { $bytes }
            }
            [pscustomobject]@{ Key = $fields[0]; Name = $fields[1]; Type = $type; Value = $value }
        }
    } finally { $reader.Dispose() }
}

function Invoke-WindowsNative {
    param([string]$Name, [string[]]$Arguments)
    # Windows PowerShell 5.1 can turn native stderr into a terminating error under Stop.
    $ErrorActionPreference = 'Continue'
    $exe = Join-Path $env:SystemRoot "System32\$Name.exe"
    $output = @(& $exe @Arguments 2>&1 | ForEach-Object { "$_" })
    if ($LASTEXITCODE -ne 0) { throw "$Name failed with exit code $LASTEXITCODE." }
    $output
}

function Save-JsonFile {
    param($Data, [string]$Path)
    $json = ConvertTo-Json -InputObject $Data -Depth 24
    [IO.File]::WriteAllText($Path, $json + [Environment]::NewLine, (New-Object Text.UTF8Encoding($false)))
}
