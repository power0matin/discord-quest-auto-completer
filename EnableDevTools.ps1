[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = "Medium")]
param(
    [string]$SettingsPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$flagName = "DANGEROUS_ENABLE_DEVTOOLS_ONLY_ENABLE_IF_YOU_KNOW_WHAT_YOURE_DOING"

if ([string]::IsNullOrWhiteSpace($SettingsPath)) {
    if ([string]::IsNullOrWhiteSpace($env:APPDATA)) {
        throw "APPDATA is not available. Pass -SettingsPath explicitly."
    }

    $SettingsPath = Join-Path $env:APPDATA "discord\settings.json"
}

$SettingsPath = [System.IO.Path]::GetFullPath($SettingsPath)
$settingsDirectory = [System.IO.Path]::GetDirectoryName($SettingsPath)

if (-not (Test-Path -LiteralPath $settingsDirectory -PathType Container)) {
    throw "Settings directory does not exist: $settingsDirectory"
}

$settings = [ordered]@{}
$settingsExists = Test-Path -LiteralPath $SettingsPath -PathType Leaf

if ($settingsExists) {
    $existingJson = [System.IO.File]::ReadAllText($SettingsPath)

    if ([string]::IsNullOrWhiteSpace($existingJson)) {
        throw "Existing settings file is empty. No changes were made."
    }

    try {
        $parsedSettings = ConvertFrom-Json -InputObject $existingJson -ErrorAction Stop
    }
    catch {
        throw "Existing settings.json is not valid JSON. No changes were made. Details: $($_.Exception.Message)"
    }

    if ($null -eq $parsedSettings -or $parsedSettings -isnot [System.Management.Automation.PSCustomObject]) {
        throw "Existing settings.json must contain a JSON object. No changes were made."
    }

    foreach ($property in $parsedSettings.PSObject.Properties) {
        $settings[$property.Name] = $property.Value
    }
}

if ($settings.Contains($flagName) -and $settings[$flagName] -eq $true) {
    Write-Output "Developer Tools are already enabled. No changes were made."
    return
}

$settings[$flagName] = $true
$updatedJson = $settings | ConvertTo-Json -Depth 100
$null = ConvertFrom-Json -InputObject $updatedJson -ErrorAction Stop

if (-not $PSCmdlet.ShouldProcess($SettingsPath, "Enable Discord Developer Tools while preserving existing settings")) {
    return
}

$tempPath = Join-Path $settingsDirectory (".settings.$([guid]::NewGuid().ToString('N')).tmp")
$backupPath = $null

try {
    $encoding = New-Object System.Text.UTF8Encoding -ArgumentList $false
    [System.IO.File]::WriteAllText($tempPath, $updatedJson + [Environment]::NewLine, $encoding)

    if ($settingsExists) {
        $backupPath = "$SettingsPath.backup.$([guid]::NewGuid().ToString('N'))"
        Copy-Item -LiteralPath $SettingsPath -Destination $backupPath -ErrorAction Stop
        [System.IO.File]::Replace($tempPath, $SettingsPath, $null)
    }
    else {
        [System.IO.File]::Move($tempPath, $SettingsPath)
    }
}
finally {
    if (Test-Path -LiteralPath $tempPath -PathType Leaf) {
        Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
    }
}

Write-Output "Developer Tools enabled."
if ($backupPath) {
    Write-Output "Original settings backup: $backupPath"
}
Write-Output "Discord was not stopped or restarted. Close/reopen Discord manually if required."
