# Drives the real window (including its cursor) in an isolated, silent profile.
param(
    [string]$Godot = 'godot',
    [ValidateSet('zh_CN','zh_TW','en','es','pt_BR','ru','de')][string]$Language = 'zh_CN',
    [switch]$TryMistakes
)
$ErrorActionPreference = 'Stop'
$project = (Get-Item -LiteralPath $PSScriptRoot).Parent.Parent.FullName
$qa = Join-Path $project '.tutorial_qa'
$mode = if ($TryMistakes) {'edge'} else {'normal'}
$name = $mode + '_' + $Language + '_' + (Get-Date -Format 'yyyyMMdd_HHmmss')
$roaming = Join-Path $qa "profiles/$name/roaming"
$local = Join-Path $qa "profiles/$name/local"
$settings = Join-Path $roaming 'AnimalExpeditionPixel'
$log = Join-Path $qa "$name.log"
New-Item -ItemType Directory -Path $settings,$local,(Join-Path $qa $name) -Force | Out-Null
New-Item -ItemType File -Path (Join-Path $qa '.gdignore') -Force | Out-Null
Set-Content -LiteralPath (Join-Path $settings 'settings.cfg') -Encoding ASCII -Value @(
    '[settings]','window_mode=0','master_volume=0','window_size=Vector2i(1280,720)','max_fps=60',('language="' + $Language + '"')
)
$previousRoaming = $env:APPDATA
$previousLocal = $env:LOCALAPPDATA
try {
    $env:APPDATA = $roaming
    $env:LOCALAPPDATA = $local
    & $Godot --path $project --windowed --resolution 1280x720 --rendering-method gl_compatibility --audio-driver Dummy --max-fps 60 --log-file $log --script res://tools/tests/tutorial_playthrough.gd -- $name
    $status = $LASTEXITCODE
} finally {
    $env:APPDATA = $previousRoaming
    $env:LOCALAPPDATA = $previousLocal
}
if ($status -ne 0 -or (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR|TUTORIAL FAIL' -Quiet) -or -not (Select-String -LiteralPath $log -Pattern 'TUTORIAL PASS' -Quiet)) {exit 1}
