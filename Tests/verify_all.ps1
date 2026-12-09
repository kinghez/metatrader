<#
.SYNOPSIS
    Syncs, strictly compiles, and verifies all MQL5 targets, MQL5 unit test scripts, and Python ML tests.
.EXAMPLE
    .\Tests\verify_all.ps1 -CompileOnly
    .\Tests\verify_all.ps1 -RunnerDir "C:\Users\...\mt5_runner"
#>
param(
    [string]$RepoRoot = (Split-Path -Parent $PSScriptRoot),
    [string]$MetaEditorPath = "C:\Program Files\MetaTrader 5 Terminal\MetaEditor64.exe",
    [string]$MetaMqlDir = "",
    [string]$RunnerDir = "",
    [switch]$CompileOnly,
    [switch]$SkipPython,
    [int]$ScriptTimeoutMs = 90000
)

$ErrorActionPreference = "Stop"

if (-not $MetaMqlDir) {
    $candidates = Get-ChildItem "$env:APPDATA\MetaQuotes\Terminal\*\MQL5" -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch 'Common' }
    if (-not $candidates -or $candidates.Count -eq 0) {
        throw "Could not auto-detect MetaQuotes Terminal MQL5 folder. Pass -MetaMqlDir explicitly."
    }
    $MetaMqlDir = ($candidates | Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName
}

if (-not (Test-Path $MetaEditorPath)) {
    throw "MetaEditor64.exe not found at '$MetaEditorPath'. Pass -MetaEditorPath explicitly."
}

$logDir = Join-Path $env:TEMP "imsf_compile_logs"
New-Item -ItemType Directory -Force -Path $logDir, "$MetaMqlDir\Include\SMC", "$MetaMqlDir\Experts", "$MetaMqlDir\Indicators", "$MetaMqlDir\Scripts", "$MetaMqlDir\Presets" | Out-Null

Write-Host "[1/4] Syncing MQL5 sources and Presets to $MetaMqlDir ..." -ForegroundColor Cyan
Copy-Item "$RepoRoot\MQL5\Include\SMC\*.mqh" "$MetaMqlDir\Include\SMC\" -Force
Copy-Item "$RepoRoot\MQL5\Experts\*.mq5"     "$MetaMqlDir\Experts\"     -Force
Copy-Item "$RepoRoot\MQL5\Indicators\*.mq5"  "$MetaMqlDir\Indicators\"  -Force
Copy-Item "$RepoRoot\MQL5\Scripts\*.mq5"     "$MetaMqlDir\Scripts\"     -Force
Copy-Item "$RepoRoot\Tests\Test_*.mq5"       "$MetaMqlDir\Scripts\"     -Force
if (Test-Path "$RepoRoot\Presets\*.set") {
    Copy-Item "$RepoRoot\Presets\*.set" "$MetaMqlDir\Presets\" -Force
}

$targets = @(
    "$MetaMqlDir\Experts\InstitutionalSMC_EA.mq5",
    "$MetaMqlDir\Experts\SMC_Prototype_EA.mq5",
    "$MetaMqlDir\Indicators\InstitutionalSMC.mq5",
    "$MetaMqlDir\Scripts\ExportSMCFeatures.mq5"
)
$testSources = Get-ChildItem "$MetaMqlDir\Scripts\Test_*.mq5" | Sort-Object Name
$testSources | ForEach-Object { $targets += $_.FullName }

Write-Host "[2/4] Compiling $($targets.Count) MQL5 targets (#property strict) ..." -ForegroundColor Cyan
$compileFailures = 0
foreach ($src in $targets) {
    $name = [System.IO.Path]::GetFileNameWithoutExtension($src)
    $log  = Join-Path $logDir "$name.log"
    if (Test-Path $log) { Remove-Item $log -Force }
    & $MetaEditorPath "/compile:$src" "/log:$log" | Out-Null
    Start-Sleep -Milliseconds 120
    $txt = Get-Content $log -Encoding Unicode -Raw
    $resLine = ($txt -split "`r?`n" | Where-Object { $_ -match 'Result:' } | Select-Object -Last 1)
    Write-Output "  COMPILE $name -> $resLine"
    if (-not ($resLine -match '0 errors?, 0 warnings?')) {
        $compileFailures++
        Write-Output $txt
    }
}
if ($compileFailures -gt 0) {
    throw "$compileFailures MQL5 target(s) failed clean compilation."
}

if (-not $CompileOnly -and $RunnerDir) {
    if (-not (Test-Path "$RunnerDir\terminal64.exe")) {
        throw "Portable runner terminal64.exe not found in '$RunnerDir'."
    }
    Write-Host "[3/4] Running $($testSources.Count) MQL5 test scripts in isolated runner '$RunnerDir' ..." -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path "$RunnerDir\MQL5\Experts", "$RunnerDir\MQL5\Scripts", "$RunnerDir\MQL5\Presets" | Out-Null
    Copy-Item "$MetaMqlDir\Experts\*.ex5" "$RunnerDir\MQL5\Experts\" -Force
    Copy-Item "$MetaMqlDir\Scripts\*.ex5" "$RunnerDir\MQL5\Scripts\" -Force
    if (Test-Path "$RepoRoot\Presets\*.set") {
        Copy-Item "$RepoRoot\Presets\*.set" "$RunnerDir\MQL5\Presets\" -Force
    }

    $testFailures = 0
    foreach ($src in $testSources) {
        $scriptName = [System.IO.Path]::GetFileNameWithoutExtension($src.Name)
        if (Test-Path "$RunnerDir\MQL5\Logs") {
            Remove-Item "$RunnerDir\MQL5\Logs\*.log" -Force -ErrorAction SilentlyContinue
        }
        $ini = Join-Path $RunnerDir "run_$scriptName.ini"
@"
[Common]
KeepPrivate=1
NewsEnable=0
[StartUp]
Script=$scriptName
Symbol=EURUSD
Period=M15
ShutdownTerminal=1
"@ | Set-Content -Path $ini -Encoding ASCII

        $proc = Start-Process -FilePath "$RunnerDir\terminal64.exe" -ArgumentList "/portable", "/skipupdate", "/config:$ini" -PassThru
        $done = $proc.WaitForExit($ScriptTimeoutMs)
        if (-not $done) {
            Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
            Write-Output "  TIMEOUT $scriptName"
            $testFailures++
            continue
        }
        Start-Sleep -Milliseconds 300
        $lines = Get-ChildItem "$RunnerDir\MQL5\Logs\*.log" -ErrorAction SilentlyContinue | ForEach-Object {
            Get-Content $_.FullName -Encoding Unicode
        }
        $summary = $lines | Where-Object { $_ -match 'TEST RESULT|ALL TESTS PASSED' } | Select-Object -Last 1
        $fails   = $lines | Where-Object { $_ -match '\[FAIL\]|\[ASSERTION FAILED\]|Failed:\s*[1-9]' }
        Write-Output "  RUN $scriptName -> $summary"
        if ($fails -or (-not $summary)) {
            $testFailures++
            $lines | Where-Object { $_ -match '\[IMSF|\[PASS\]|\[FAIL\]|ASSERTION FAILED|TEST RESULT|ALL TESTS PASSED|PASSED\.' } | Write-Output
        }
    }
    if ($testFailures -gt 0) {
        throw "$testFailures MQL5 test script(s) failed or timed out."
    }
} elseif (-not $CompileOnly) {
    Write-Host "[3/4] Skipping MQL5 script execution (-RunnerDir not supplied; prevents touching any live MT5 terminal)." -ForegroundColor Yellow
}

if (-not $SkipPython) {
    Write-Host "[4/4] Running Python pytest suite ..." -ForegroundColor Cyan
    if ($RepoRoot -match '^\\\\wsl\.localhost\\[^\\]+\\(.+)$') {
        $wslPath = "/" + ($Matches[1] -replace '\\', '/')
        wsl bash -c "cd '$wslPath' && ./Python/.venv/bin/python -m pytest -v"
        if ($LASTEXITCODE -ne 0) { throw "pytest failed cleanly with code $LASTEXITCODE" }
    } else {
        $py = Join-Path $RepoRoot "Python\.venv\Scripts\python.exe"
        if (-not (Test-Path $py)) { $py = "python" }
        & $py -m pytest -v
        if ($LASTEXITCODE -ne 0) { throw "pytest failed cleanly with code $LASTEXITCODE" }
    }
}

Write-Host "ALL VERIFICATION CHECKS PASSED." -ForegroundColor Green
