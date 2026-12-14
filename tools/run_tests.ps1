# Runs every test scene in scenes/tests/ headless and reports failures.
# Usage:  .\tools\run_tests.ps1 [-Godot <path to Godot console exe>] [-Only test_pulse]
# Exit code: number of failed scenes (0 = all passed).
# A scene fails if any check fails, if it does not finish, or if Godot prints an error or warning.

param(
    [string]$Godot = $env:GODOT,
    [string]$Only = ""
)

# "Continue", not "Stop": in Windows PowerShell 5.1, 2>&1 on a native exe turns each stderr
# line into an error record, and "Stop" would abort on the first one Godot prints.
$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (-not $Godot) {
    foreach ($name in @("godot", "godot4", "Godot_v4.6-stable_win64_console")) {
        $cmd = Get-Command $name -ErrorAction SilentlyContinue
        if ($cmd) { $Godot = $cmd.Source; break }
    }
}
if (-not $Godot) {
    Write-Host "Godot not found. Install Godot 4.6+ and put it on PATH, or pass -Godot <path> or set `$env:GODOT." -ForegroundColor Red
    exit 100
}

# Scenes that need a real GPU and window are not part of the headless suite.
$skip = @("test_stress.tscn")

Write-Host "Importing project (builds .godot/ and the class_name cache)..."
& $Godot --headless --path . --import 2>&1 | Out-Null

$scenes = Get-ChildItem "scenes/tests/test_*.tscn" | Where-Object { $skip -notcontains $_.Name }
if ($Only) { $scenes = $scenes | Where-Object { $_.BaseName -eq $Only } }

$failed = 0
foreach ($scene in $scenes) {
    $res = "res://scenes/tests/$($scene.Name)"
    Write-Host "`n=== $($scene.BaseName) ==="
    $lines = & $Godot --headless --path . --fixed-fps 60 --quit-after 3600 $res 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    $lines | ForEach-Object { Write-Host $_ }
    $problems = @($lines | Where-Object { $_ -match "SCRIPT ERROR|^ERROR:|^WARNING:|Parse Error|Failed to load" })
    $finished = @($lines | Where-Object { $_ -match "^RESULT " }).Count -gt 0
    if ($code -ne 0 -or $problems.Count -gt 0 -or -not $finished) {
        $failed++
        Write-Host "--> FAILED (exit $code, $($problems.Count) errors/warnings, finished: $finished)" -ForegroundColor Red
    } else {
        Write-Host "--> ok" -ForegroundColor Green
    }
}

Write-Host "`n$($scenes.Count - $failed) of $($scenes.Count) test scenes passed."
exit $failed
