$ErrorActionPreference = 'Stop'

$ProjectRoot = $PSScriptRoot
$HostName = '127.0.0.1'
$Port = 8080
$AppUrl = "http://localhost:$Port/"
$ProfileDir = Join-Path $env:LOCALAPPDATA 'sanksi-v2-browser'

function Test-PortOpen {
    param(
        [string]$TargetHost,
        [int]$TargetPort
    )
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $async = $client.BeginConnect($TargetHost, $TargetPort, $null, $null)
        if ($async.AsyncWaitHandle.WaitOne(150, $false)) {
            $client.EndConnect($async)
            return $true
        }
        return $false
    }
    catch {
        return $false
    }
    finally {
        $client.Dispose()
    }
}

function Find-PhpExecutable {
    $cmd = Get-Command php -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $candidates = @(
        "$env:LocalAppData\Microsoft\WinGet\Links\php.exe",
        'C:\xampp\php\php.exe',
        'C:\laragon\bin\php\php.exe'
    )
    foreach ($path in $candidates) {
        if (Test-Path $path) { return $path }
    }
    return $null
}

function Find-AppBrowser {
    $candidates = @(
        "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
        "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
        "$env:LocalAppData\Google\Chrome\Application\chrome.exe",
        "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
        "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
    )
    foreach ($path in $candidates) {
        if (Test-Path $path) { return $path }
    }
    return $null
}

function Show-ErrorPopup {
    param([string]$Message)
    Add-Type -AssemblyName PresentationFramework -ErrorAction SilentlyContinue
    [System.Windows.MessageBox]::Show($Message, 'Sanksi V2 Launcher', 'OK', 'Error') | Out-Null
}

$serverProcess = $null
$startedByScript = $false

try {
    if (-not (Test-PortOpen -TargetHost $HostName -TargetPort $Port)) {
        $phpExe = Find-PhpExecutable
        if (-not $phpExe) {
            Show-ErrorPopup 'PHP tidak ditemukan di sistem. Pastikan PHP sudah terpasang dan ada di PATH.'
            exit 1
        }

        $serverProcess = Start-Process -FilePath $phpExe `
            -ArgumentList 'spark', 'serve' `
            -WorkingDirectory $ProjectRoot `
            -WindowStyle Hidden `
            -PassThru
        $startedByScript = $true

        $ready = $false
        for ($i = 0; $i -lt 50; $i++) {
            if ($serverProcess.HasExited) {
                Show-ErrorPopup "Server PHP berhenti sebelum siap (exit code: $($serverProcess.ExitCode))."
                exit 1
            }
            if (Test-PortOpen -TargetHost $HostName -TargetPort $Port) {
                $ready = $true
                break
            }
            Start-Sleep -Milliseconds 200
        }

        if (-not $ready) {
            Show-ErrorPopup "Server PHP tidak merespons di $AppUrl dalam 10 detik."
            exit 1
        }
    }

    $browserExe = Find-AppBrowser
    if ($browserExe) {
        if (-not (Test-Path $ProfileDir)) {
            New-Item -ItemType Directory -Path $ProfileDir -Force | Out-Null
        }

        $browserArgs = @(
            "--app=$AppUrl",
            "--user-data-dir=`"$ProfileDir`"",
            '--no-first-run',
            '--no-default-browser-check'
        )
        Start-Process -FilePath $browserExe -ArgumentList $browserArgs -Wait
    }
    else {
        Start-Process $AppUrl
    }
}
finally {
    if ($startedByScript -and $serverProcess -and (-not $serverProcess.HasExited)) {
        & taskkill.exe /PID $serverProcess.Id /T /F | Out-Null
    }
}
