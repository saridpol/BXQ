<#
.SYNOPSIS
    Build & deploy BXQ MT5 Expert Advisor(s) on any Windows machine.
.EXAMPLE
    .\scripts\build.ps1
    .\scripts\build.ps1 -Target "BXQ_V.3.0.mq5"
    .\scripts\build.ps1 -MetaEditorPath "C:\Program Files\MetaTrader 5\metaeditor64.exe" -TerminalDataPath "C:\Users\Me\AppData\Roaming\MetaQuotes\Terminal\<HASH>"
#>
param(
    [string]$Target = "BXQ_V.3.0.mq5",
    [string]$MetaEditorPath = "",
    [string]$TerminalDataPath = ""
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$SourceFile = Join-Path $RepoRoot "MQL5\Experts\$Target"

if (-not (Test-Path $SourceFile)) {
    throw "Source file not found: $SourceFile"
}

# 1) Auto-detect metaeditor64.exe if not provided
if (-not $MetaEditorPath) {
    $candidates = @(
        "C:\Program Files\MetaTrader 5 EXNESS\metaeditor64.exe",
        "C:\Program Files\MetaTrader 5\metaeditor64.exe",
        "C:\Program Files (x86)\MetaTrader 5\metaeditor64.exe"
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { $MetaEditorPath = $c; break }
    }
    if (-not $MetaEditorPath) {
        $found = Get-ChildItem "C:\Program Files" -Filter "metaeditor64.exe" -Recurse -Depth 2 -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($found) { $MetaEditorPath = $found.FullName }
    }
}
if (-not $MetaEditorPath -or -not (Test-Path $MetaEditorPath)) {
    throw "Could not find metaeditor64.exe. Pass -MetaEditorPath explicitly."
}

# 2) Auto-detect MT5 Terminal Data Folder if not provided
if (-not $TerminalDataPath) {
    $termRoot = Join-Path $env:APPDATA "MetaQuotes\Terminal"
    if (Test-Path $termRoot) {
        $dirs = Get-ChildItem $termRoot -Directory | Where-Object { Test-Path (Join-Path $_.FullName "MQL5\Experts") } | Sort-Object LastWriteTime -Descending
        if ($dirs) { $TerminalDataPath = $dirs[0].FullName }
    }
}
if (-not $TerminalDataPath -or -not (Test-Path (Join-Path $TerminalDataPath "MQL5\Experts"))) {
    throw "Could not detect MT5 Terminal Data Folder. Pass -TerminalDataPath explicitly."
}

$DestMq5 = Join-Path $TerminalDataPath "MQL5\Experts\$Target"
$DestEx5 = $DestMq5 -replace '\.mq5$', '.ex5'
$LogFile = Join-Path $RepoRoot "build_compile.log"

Write-Host "MetaEditor : $MetaEditorPath" -ForegroundColor Cyan
Write-Host "Source     : $SourceFile" -ForegroundColor Cyan
Write-Host "Deploy To  : $DestMq5" -ForegroundColor Cyan

Copy-Item $SourceFile $DestMq5 -Force
Start-Process $MetaEditorPath -ArgumentList "/compile:`"$DestMq5`"", "/log:`"$LogFile`"" -Wait

if (Test-Path $LogFile) {
    Get-Content $LogFile | Select-Object -Last 8
}

if (Test-Path $DestEx5) {
    Write-Host "`nBUILD SUCCEEDED: $DestEx5" -ForegroundColor Green
} else {
    throw "Build failed: $DestEx5 was not generated. Check $LogFile"
}
