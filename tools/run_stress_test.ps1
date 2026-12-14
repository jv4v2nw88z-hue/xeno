# Runs the week-one point-cloud stress test (scenes/tests/test_stress.tscn) in a 1920x1080 window
# and copies the result to docs/stress-test-latest.md.
# Usage:  .\tools\run_stress_test.ps1 [-Godot <path to Godot console exe>]
# Takes about 40 seconds. Don't touch the window while it runs.

param([string]$Godot = $env:GODOT)

# "Continue", not "Stop": in Windows PowerShell 5.1, 2>&1 on a native exe turns each stderr
# line into an error record, and "Stop" would abort on the first one Godot prints.
$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (-not $Godot) {
    foreach ($name in @("godot_console", "godot4_console", "godot", "godot4")) {
        $cmd = Get-Command $name -ErrorAction SilentlyContinue
        if ($cmd) { $Godot = $cmd.Source; break }
    }
}
if (-not $Godot) {
    Write-Host "Godot not found. Install Godot 4.6+ and put it on PATH, or pass -Godot <path> or set `$env:GODOT." -ForegroundColor Red
    exit 100
}

& $Godot --headless --path . --import 2>&1 | Out-Null
& $Godot --path . --resolution 1920x1080 --position 0,0 res://scenes/tests/test_stress.tscn 2>&1 | ForEach-Object { Write-Host "$_" }
$code = $LASTEXITCODE

$result = Join-Path $env:APPDATA "Godot\app_userdata\Xeno\stress_test_result.md"
if (Test-Path $result) {
    Copy-Item $result "docs/stress-test-latest.md" -Force
    Write-Host "`nCopied to docs/stress-test-latest.md"
} else {
    Write-Warning "No result file at $result"
}
exit $code
