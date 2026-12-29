# This runs locally. It does not log in, upload files, or set a build live.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidatePattern('^[1-9][0-9]{0,9}$')][string]$AppId,
    [Parameter(Mandatory = $true)][ValidatePattern('^[1-9][0-9]{0,9}$')][string]$DepotId,
    [switch]$MakeUploadFile
)
$ErrorActionPreference = "Stop"
if ($AppId -eq $DepotId -or [int64]$AppId -gt 4294967295 -or [int64]$DepotId -gt 4294967295) {
    throw "Check the App ID and Windows Depot ID in Steamworks."
}
$bundle = Split-Path -Parent $PSScriptRoot
$game = Join-Path $bundle "windows"
$checks = Join-Path $bundle "SHA256SUMS.txt"
$expected = @{}
foreach ($line in Get-Content -LiteralPath $checks -Encoding UTF8) {
    if ($line -notmatch '^([a-f0-9]{64})  (.+)$') { throw "Invalid build manifest" }
    $expected[$Matches[2]] = $Matches[1]
}
if (-not $expected.ContainsKey("AnimalExpedition.exe") -or -not $expected.ContainsKey("AnimalExpedition.pck")) {
    throw "Missing Windows game files in the manifest."
}
$files = @(Get-ChildItem -LiteralPath $game -File -Force -Recurse)
if ($files.Count -ne $expected.Count) { throw "File count changed. Use a clean, verified windows folder." }
foreach ($file in $files) {
    $rel = $file.FullName.Substring($game.Length + 1).Replace("\", "/")
    if (-not $expected.ContainsKey($rel) -or (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -ne $expected[$rel]) {
        throw "Unexpected or modified file: $rel"
    }
}
$preview = if ($MakeUploadFile) { "0" } else { "1" }
$mode = if ($MakeUploadFile) { "upload" } else { "preview" }
$outPath = Join-Path $PSScriptRoot ("app_" + $mode + ".vdf")
$script = @"
"AppBuild"
{
    "AppID" "$AppId"
    "Desc" "Animal Expedition Windows x64 - $(Split-Path -Leaf $bundle)"
    "ContentRoot" "..\windows"
    "BuildOutput" "..\steam-output"
    "Preview" "$preview"
    "Depots"
    {
        "$DepotId"
        {
            "FileMapping"
            {
                "LocalPath" "*"
                "DepotPath" "."
                "Recursive" "1"
            }
        }
    }
}
"@
if ((Split-Path -Leaf $bundle) -notmatch '^[A-Za-z0-9_.-]+$') { throw "Keep the original build folder name." }
[System.IO.File]::WriteAllText($outPath, $script, [System.Text.UTF8Encoding]::new($false))
Write-Output "Verified $($files.Count) files. Wrote $outPath. No network request made."
