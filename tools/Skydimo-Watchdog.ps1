$ErrorActionPreference = 'Stop'

$stateRoot = Join-Path $env:LOCALAPPDATA 'SkydimoWatchdog'
$watchdogLog = Join-Path $stateRoot 'watchdog.log'
$heartbeatFile = Join-Path $stateRoot 'last-heartbeat.txt'
$listenPort = 48275

New-Item -ItemType Directory -Force -Path $stateRoot | Out-Null

function Write-WatchdogLog([string]$Message) {
    Add-Content -LiteralPath $watchdogLog -Value "$(Get-Date -Format o) $Message"
}

function Restart-Skydimo {
    Write-WatchdogLog 'Firmware heartbeat failed; recovery started.'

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

    if ($device) {
        $pnpOutput = & pnputil.exe /restart-device $device.InstanceId 2>&1
        if ($LASTEXITCODE -ne 0) {
            Write-WatchdogLog "PnP restart failed: $($pnpOutput -join ' ')"
        } else {
            Write-WatchdogLog "PnP restart succeeded: $($device.InstanceId)"
        }
        Start-Sleep -Seconds 4
    } else {
        Write-WatchdogLog 'CH340 device not found.'
    }

    if ($signalExe -and (Test-Path -LiteralPath $signalExe)) {
        Start-Process -FilePath $signalExe -WindowStyle Hidden
        Write-WatchdogLog "SignalRGB restarted from $signalExe."
    } else {
        Write-WatchdogLog 'SignalRGB executable was not found.'
    }
}

$localEndpoint = [Net.IPEndPoint]::new([Net.IPAddress]::Loopback, $listenPort)
$udpClient = [Net.Sockets.UdpClient]::new($localEndpoint)
Write-WatchdogLog "Listening on 127.0.0.1:$listenPort."

try {
    while ($true) {
        $remoteEndpoint = [Net.IPEndPoint]::new([Net.IPAddress]::Any, 0)
        $packet = $udpClient.Receive([ref]$remoteEndpoint)
        $message = [Text.Encoding]::ASCII.GetString($packet)

        if ($message -eq 'SKYDIMO_OK') {
            Set-Content -LiteralPath $heartbeatFile -Value (Get-Date -Format o) -NoNewline
            continue
        }

        if ($message -eq 'SKYDIMO_RESET') {
            Restart-Skydimo
        }
    }
} catch {
    Write-WatchdogLog "Fatal watchdog error: $($_.Exception.Message)"
    throw
} finally {
    $udpClient.Dispose()
}
