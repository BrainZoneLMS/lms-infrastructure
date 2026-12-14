# ======================================================================
# PowerShell Script: Dung Frontend, API Gateway, 6 Microservices,
# AI Recommendation Service va (tuy chon) Ha tang Docker BrainZone LMS.
# Tu dong nhan dien thu muc goc workspace (du chay tu root hay lms-infrastructure\local-dev).
# ======================================================================
param(
    [switch]$IncludeDocker
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Resolve-WorkspaceRoot {
    param([string]$StartDir)
    $curr = $StartDir
    for ($i = 0; $i -lt 5; $i++) {
        if (-not $curr) { break }
        if (Test-Path (Join-Path $curr 'lms-infrastructure\docker-compose.yml')) {
            return $curr
        }
        $parent = Split-Path -Path $curr -Parent
        if (-not $parent -or $parent -eq $curr) { break }
        $curr = $parent
    }
    return $StartDir
}

$scriptDir = $PSScriptRoot
if (-not $scriptDir) { $scriptDir = (Get-Location).Path }
$root = Resolve-WorkspaceRoot -StartDir $scriptDir

$services = @(
    @{ Port = 5173; Name = 'BrainZone Web' },
    @{ Port = 8080; Name = 'LMS API Gateway' },
    @{ Port = 8081; Name = 'Auth Service' },
    @{ Port = 8082; Name = 'Course Service' },
    @{ Port = 8083; Name = 'Enrollment Service' },
    @{ Port = 8084; Name = 'Assessment Service' },
    @{ Port = 8085; Name = 'Community Service' },
    @{ Port = 8086; Name = 'Notification Service' },
    @{ Port = 8087; Name = 'Recommendation AI Service' }
)

Write-Host "======================================================================" -ForegroundColor Yellow
Write-Host "          DUNG CAC SERVICE TRONG DU AN BRAINZONE LMS" -ForegroundColor Yellow
Write-Host "======================================================================" -ForegroundColor Yellow

foreach ($svc in $services) {
    $pids = Get-NetTCPConnection -LocalPort $svc.Port -State Listen -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty OwningProcess -Unique

    if ($pids) {
        foreach ($procId in $pids) {
            try {
                $proc = Get-CimInstance Win32_Process -Filter "ProcessId = $procId" -ErrorAction SilentlyContinue
                Stop-Process -Id $procId -Force -ErrorAction Stop
                Write-Host "[STOP] $($svc.Name) (Port $($svc.Port), PID $procId)" -ForegroundColor Green

                # Neu tien trinh cha la Maven launcher hoac uvicorn reloader thi tat luon cho gon
                if ($proc -and $proc.ParentProcessId) {
                    $parent = Get-CimInstance Win32_Process -Filter "ProcessId = $($proc.ParentProcessId)" -ErrorAction SilentlyContinue
                    if ($parent -and ($parent.CommandLine -like '*spring-boot:run*' -or $parent.CommandLine -like '*uvicorn*')) {
                        Stop-Process -Id $parent.ProcessId -Force -ErrorAction SilentlyContinue
                    }
                }
            } catch {
                Write-Warning "Khong the tat PID $procId (Port $($svc.Port)): $_"
            }
        }
    } else {
        Write-Host "[IDLE] $($svc.Name) (Port $($svc.Port)) khong dang chay." -ForegroundColor DarkGray
    }
}

$stopDocker = $IncludeDocker.IsPresent
if (-not $stopDocker) {
    $confirm = Read-Host "`nBan co muon tat luon Ha tang Docker (Postgres, Redis, RabbitMQ, MinIO, Mailpit) khong? (y/N)"
    $stopDocker = ($confirm -eq 'y' -or $confirm -eq 'Y')
}

if ($stopDocker) {
    $mailpitRunning = (& docker ps --filter "name=^/mailpit$" --format "{{.Names}}" 2>$null)
    if ($mailpitRunning) {
        & docker stop mailpit | Out-Null
        Write-Host "[STOP] Mailpit container" -ForegroundColor Green
    }

    $infraDir = Join-Path $root 'lms-infrastructure'
    if (Test-Path $infraDir) {
        Push-Location $infraDir
        try {
            $overrideFile = Join-Path $infraDir 'docker-compose.override.yml'
            if (Test-Path $overrideFile) {
                & docker compose -f docker-compose.yml -f docker-compose.override.yml down
            } else {
                & docker compose -f docker-compose.yml down
            }
            Write-Host "[OK] Da tat ha tang Docker (du lieu volume van duoc giu nguyen)." -ForegroundColor Green
        } finally {
            Pop-Location
        }
    }
}
