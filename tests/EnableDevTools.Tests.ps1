$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) "EnableDevTools.ps1"
$flagName = "DANGEROUS_ENABLE_DEVTOOLS_ONLY_ENABLE_IF_YOU_KNOW_WHAT_YOURE_DOING"
if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
    throw "EnableDevTools.ps1 was not found: $scriptPath"
}

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) {
        throw "ASSERTION FAILED: $Message"
    }
}

function Read-JsonFile {
    param([string]$Path)
    return ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($Path)) -ErrorAction Stop
}

$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) "questmaster-devtools-test-$([guid]::NewGuid().ToString('N'))"
$null = New-Item -ItemType Directory -Path $tempRoot

try {
    $settingsPath = Join-Path $tempRoot "settings.json"
    $initial = [ordered]@{
        theme = "dark"
        locale = "en-US"
        nested = [ordered]@{ keep = $true; count = 7 }
        DANGEROUS_ENABLE_DEVTOOLS_ONLY_ENABLE_IF_YOU_KNOW_WHAT_YOURE_DOING = $false
    }
    $encoding = New-Object System.Text.UTF8Encoding -ArgumentList $false
    [System.IO.File]::WriteAllText($settingsPath, ($initial | ConvertTo-Json -Depth 20), $encoding)

    $before = [System.IO.File]::ReadAllText($settingsPath)
    & $scriptPath -SettingsPath $settingsPath -WhatIf | Out-Null
    $afterWhatIf = [System.IO.File]::ReadAllText($settingsPath)
    Assert-True ($before -ceq $afterWhatIf) "WhatIf must not modify settings.json"

    & $scriptPath -SettingsPath $settingsPath | Out-Null
    $updated = Read-JsonFile $settingsPath
    Assert-True ($updated.DANGEROUS_ENABLE_DEVTOOLS_ONLY_ENABLE_IF_YOU_KNOW_WHAT_YOURE_DOING -eq $true) "DevTools flag must be enabled"
    Assert-True ($updated.theme -eq "dark") "Existing theme must be preserved"
    Assert-True ($updated.locale -eq "en-US") "Existing locale must be preserved"
    Assert-True ($updated.nested.keep -eq $true) "Nested settings must be preserved"
    Assert-True ($updated.nested.count -eq 7) "Nested numeric settings must be preserved"

    $backups = @(Get-ChildItem -LiteralPath $tempRoot -Filter "settings.json.backup.*" -File)
    Assert-True ($backups.Count -eq 1) "Exactly one backup must be created"
    $backup = Read-JsonFile $backups[0].FullName
    Assert-True ($backup.DANGEROUS_ENABLE_DEVTOOLS_ONLY_ENABLE_IF_YOU_KNOW_WHAT_YOURE_DOING -eq $false) "Backup must contain original settings"

    & $scriptPath -SettingsPath $settingsPath | Out-Null
    $backupsAfterSecondRun = @(Get-ChildItem -LiteralPath $tempRoot -Filter "settings.json.backup.*" -File)
    Assert-True ($backupsAfterSecondRun.Count -eq 1) "Repeated execution must be idempotent"

    $invalidPath = Join-Path $tempRoot "invalid.json"
    [System.IO.File]::WriteAllText($invalidPath, "{ invalid json", $encoding)
    $invalidBefore = [System.IO.File]::ReadAllText($invalidPath)
    $failedAsExpected = $false
    try {
        & $scriptPath -SettingsPath $invalidPath | Out-Null
    }
    catch {
        $failedAsExpected = $true
    }
    Assert-True $failedAsExpected "Malformed JSON must be rejected"
    Assert-True (([System.IO.File]::ReadAllText($invalidPath)) -ceq $invalidBefore) "Malformed settings must remain unchanged"

    $wrongTypeValues = @("true", 1)
    foreach ($wrongType in $wrongTypeValues) {
        $wrongTypePath = Join-Path $tempRoot ("wrong-type-{0}.json" -f $wrongType.GetType().Name)
        $wrongTypeSettings = [ordered]@{ theme = "dark" }
        $wrongTypeSettings[$flagName] = $wrongType
        [System.IO.File]::WriteAllText($wrongTypePath, ($wrongTypeSettings | ConvertTo-Json -Depth 20), $encoding)

        & $scriptPath -SettingsPath $wrongTypePath | Out-Null
        $normalized = Read-JsonFile $wrongTypePath
        $normalizedFlag = $normalized.PSObject.Properties[$flagName].Value
        Assert-True (($normalizedFlag -is [bool]) -and $normalizedFlag) "A non-Boolean flag value must be normalized to Boolean true"
    }

    $newPath = Join-Path $tempRoot "new-settings.json"
    & $scriptPath -SettingsPath $newPath | Out-Null
    $newSettings = Read-JsonFile $newPath
    Assert-True ($newSettings.DANGEROUS_ENABLE_DEVTOOLS_ONLY_ENABLE_IF_YOU_KNOW_WHAT_YOURE_DOING -eq $true) "Missing settings file must be created"

    Write-Output "EnableDevTools.Tests.ps1: PASS"
}
finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force
    }
}
