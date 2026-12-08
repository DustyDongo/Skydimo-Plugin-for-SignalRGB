$ErrorActionPreference = 'Stop'

$marker = 'SKYDIMO_WATCHDOG_RESET_REQUIRED'
$stateRoot = Join-Path $env:LOCALAPPDATA 'SkydimoWatchdog'
$stateFile = Join-Path $stateRoot 'last-marker.txt'
$signalLogRoot = Join-Path $env:LOCALAPPDATA 'WhirlwindFX\SignalRgb\Logs'
$watchdogLog = Join-Path $stateRoot 'watchdog.log'

New-Item -ItemType Directory -Force -Path $stateRoot | Out-Null

function Write-WatchdogLog([string]$Message) {
    Add-Content -LiteralPath $watchdogLog -Value "$(Get-Date -Format o) $Message"
}

$latestLog = Get-ChildItem -LiteralPath $signalLogRoot -File -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1

if (-not $latestLog) { exit 0 }

$markerLine = Select-String -LiteralPath $latestLog.FullName -Pattern $marker -SimpleMatch |
    Select-Object -Last 1

if (-not $markerLine) { exit 0 }

$markerId = "$($latestLog.Name):$($markerLine.LineNumber):$($markerLine.Line)"
$lastMarkerId = if (Test-Path -LiteralPath $stateFile) {
    Get-Content -Raw -LiteralPath $stateFile
} else {
    ''
}

if ($markerId -eq $lastMarkerId) { exit 0 }

Set-Content -LiteralPath $stateFile -Value $markerId -NoNewline
Write-WatchdogLog "Recovery requested by $($latestLog.Name), line $($markerLine.LineNumber)."

$signalProcess = Get-Process -Name SignalRgb -ErrorAction SilentlyContinue | Select-Object -First 1
$signalExe = if ($signalProcess) { $signalProcess.Path } else { $null }

if (-not $signalExe -or -not (Test-Path -LiteralPath $signalExe)) {
    $signalExe = Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'VortxEngine\app-*\Signal-x64\SignalRgb.exe') -File |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1 -ExpandProperty FullName
}

Get-Process -Name SignalRgb -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 2

$device = Get-PnpDevice -PresentOnly | Where-Object {
    $_.InstanceId -like 'USB\VID_1A86&PID_7523*'
} | Select-Object -First 1

if (-not $device) {
    Write-WatchdogLog 'CH340 device not found; SignalRGB will be restarted without a device reset.'
} else {
    $pnpOutput = & pnputil.exe /restart-device $device.InstanceId 2>&1
    Write-WatchdogLog "PnP restart: $($pnpOutput -join ' ')"
    Start-Sleep -Seconds 4
}

if ($signalExe -and (Test-Path -LiteralPath $signalExe)) {
    Start-Process -FilePath $signalExe -WindowStyle Hidden
    Write-WatchdogLog "SignalRGB restarted from $signalExe."
} else {
    Write-WatchdogLog 'SignalRGB executable was not found.'
    exit 1
}
