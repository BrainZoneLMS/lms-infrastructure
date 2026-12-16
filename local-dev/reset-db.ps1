# ======================================================================
# PowerShell Script: Reset / Xoa sach du lieu trong CSDL BrainZone LMS
# Ho tro:
#   - Mode 'truncate' (mac dinh): Xoa sach du lieu cac bang trong 6 PostgreSQL DB
#     (giu nguyen schema Flyway, bang roles, notification_templates) + FLUSHALL Redis.
#   - Mode 'volumes': Xoa toan bo Docker volumes (docker compose down -v) de
#     khoi tao lai tu dau 100%.
#   - Chon le tung thanh phan: -Only auth,course,redis
#   - Tuy chon don them MinIO objects (-IncludeMinio) & RabbitMQ queues (-IncludeRabbit)
#   - Kiem tra thu ma khong xoa gi: -DryRun
# ======================================================================
param(
    [ValidateSet('truncate', 'volumes')]
    [string]$Mode = 'truncate',
    [string[]]$Only,
    [switch]$SkipRedis,
    [switch]$IncludeSeedTables,
    [switch]$IncludeMinio,
    [switch]$IncludeRabbit,
    [switch]$Force,
    [switch]$DryRun
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$ErrorActionPreference = 'Stop'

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

function Read-DotEnv {
    param([string]$Path)
    $map = @{}
    if (-not (Test-Path $Path)) { return $map }
    foreach ($line in (Get-Content -Path $Path -Encoding UTF8)) {
        $trimmed = $line.Trim()
        if (-not $trimmed -or $trimmed.StartsWith('#')) { continue }
        $idx = $trimmed.IndexOf('=')
        if ($idx -le 0) { continue }
        $k = $trimmed.Substring(0, $idx).Trim()
        $v = $trimmed.Substring($idx + 1).Trim()
        if (($v.StartsWith('"') -and $v.EndsWith('"')) -or ($v.StartsWith("'") -and $v.EndsWith("'"))) {
            if ($v.Length -ge 2) { $v = $v.Substring(1, $v.Length - 2) }
        }
        $map[$k] = $v
    }
    return $map
}

function Get-EnvOrDefault {
    param([hashtable]$EnvMap, [string]$Key, [string]$Default)
    if ($EnvMap.ContainsKey($Key) -and $EnvMap[$Key]) { return $EnvMap[$Key] }
    return $Default
}

function Resolve-TargetAlias {
    param([string]$Alias)
    switch ($Alias.Trim().ToLower()) {
        'auth'              { return 'auth' }
        'auth_db'           { return 'auth' }
        'postgres_auth'     { return 'auth' }
        'course'            { return 'course' }
        'course_db'         { return 'course' }
        'postgres_course'   { return 'course' }
        'community'         { return 'community' }
        'community_db'      { return 'community' }
        'postgres_community'{ return 'community' }
        'enrollment'        { return 'enrollment' }
        'enrollment_db'     { return 'enrollment' }
        'postgres_enrollment'{ return 'enrollment' }
        'assessment'        { return 'assessment' }
        'assessment_db'     { return 'assessment' }
        'postgres_assessment'{ return 'assessment' }
        'notification'      { return 'notification' }
        'notification_db'   { return 'notification' }
        'postgres_notification'{ return 'notification' }
        'redis'             { return 'redis' }
        default             { return $null }
    }
}

$scriptDir = $PSScriptRoot
if (-not $scriptDir) { $scriptDir = (Get-Location).Path }
$root = Resolve-WorkspaceRoot -StartDir $scriptDir
$infraDir = Join-Path $root 'lms-infrastructure'
$envMap = Read-DotEnv -Path (Join-Path $infraDir '.env')

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Error "Khong tim thay 'docker' trong PATH."
    exit 1
}

$oldPref = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
& docker info *> $null
$dockerReady = ($LASTEXITCODE -eq 0)
$ErrorActionPreference = $oldPref
if (-not $dockerReady) {
    Write-Error "Docker Desktop chua chay. Vui long mo Docker Desktop roi thu lai."
    exit 1
}

$allDbSpecs = @(
    @{
        Key       = 'auth'
        Label     = 'Auth DB'
        Container = 'postgres_auth'
        Database  = Get-EnvOrDefault $envMap 'AUTH_DB_NAME' 'auth_db'
        User      = Get-EnvOrDefault $envMap 'AUTH_DB_USER' 'auth_user'
        KeepTables = @('flyway_schema_history', 'roles')
    },
    @{
        Key       = 'course'
        Label     = 'Course DB'
        Container = 'postgres_course'
        Database  = Get-EnvOrDefault $envMap 'COURSE_DB_NAME' 'course_db'
        User      = Get-EnvOrDefault $envMap 'COURSE_DB_USER' 'course_user'
        KeepTables = @('flyway_schema_history', 'categories')
    },
    @{
        Key       = 'community'
        Label     = 'Community DB'
        Container = 'postgres_community'
        Database  = Get-EnvOrDefault $envMap 'COMMUNITY_DB_NAME' 'community_db'
        User      = Get-EnvOrDefault $envMap 'COMMUNITY_DB_USER' 'comm_user'
        KeepTables = @('flyway_schema_history')
    },
    @{
        Key       = 'enrollment'
        Label     = 'Enrollment DB'
        Container = 'postgres_enrollment'
        Database  = Get-EnvOrDefault $envMap 'ENROLLMENT_DB_NAME' 'enrollment_db'
        User      = Get-EnvOrDefault $envMap 'ENROLLMENT_DB_USER' 'enroll_user'
        KeepTables = @('flyway_schema_history')
    },
    @{
        Key       = 'assessment'
        Label     = 'Assessment DB'
        Container = 'postgres_assessment'
        Database  = Get-EnvOrDefault $envMap 'ASSESSMENT_DB_NAME' 'assessment_db'
        User      = Get-EnvOrDefault $envMap 'ASSESSMENT_DB_USER' 'assess_user'
        KeepTables = @('flyway_schema_history')
    },
    @{
        Key       = 'notification'
        Label     = 'Notification DB'
        Container = 'postgres_notification'
        Database  = Get-EnvOrDefault $envMap 'NOTIFICATION_DB_NAME' 'notification_db'
        User      = Get-EnvOrDefault $envMap 'NOTIFICATION_DB_USER' 'notif_user'
        KeepTables = @('flyway_schema_history', 'notification_templates')
    }
)

$selectedKeys = @()
if ($Only -and $Only.Count -gt 0) {
    foreach ($raw in $Only) {
        foreach ($part in ($raw -split ',')) {
            $token = $part.Trim()
            if (-not $token) { continue }
            $resolved = Resolve-TargetAlias -Alias $token
            if (-not $resolved) {
                Write-Error "Ten target khong hop le trong -Only: '$token'. Hop le: auth, course, community, enrollment, assessment, notification, redis."
                exit 1
            }
            if ($selectedKeys -notcontains $resolved) {
                $selectedKeys += $resolved
            }
        }
    }
} else {
    $selectedKeys = @('auth', 'course', 'community', 'enrollment', 'assessment', 'notification', 'redis')
}

if ($SkipRedis) {
    $selectedKeys = @($selectedKeys | Where-Object { $_ -ne 'redis' })
}

$targetDbs = @($allDbSpecs | Where-Object { $selectedKeys -contains $_.Key })
$doRedis = ($selectedKeys -contains 'redis')

Write-Host "======================================================================" -ForegroundColor Red
Write-Host "               RESET DU LIEU CSDL - BRAINZONE LMS" -ForegroundColor Red
Write-Host "======================================================================" -ForegroundColor Red
Write-Host "Workspace : $root" -ForegroundColor DarkGray
Write-Host "Che do    : $Mode$(if ($DryRun) { ' (DRY-RUN - KHONG XOA THAT)' })" -ForegroundColor Yellow

if ($Mode -eq 'volumes') {
    Write-Host "Pham vi   : XOA TOAN BO DOCKER VOLUMES (6 PostgreSQL + Redis + RabbitMQ + MinIO)." -ForegroundColor Red
    if ($Only) {
        Write-Warning "Che do '-Mode volumes' se xoa toan bo volume Docker Compose (bo qua -Only)."
    }
} else {
    $dbNames = if ($targetDbs.Count -gt 0) { ($targetDbs | ForEach-Object { $_.Database }) -join ', ' } else { '(khong chon DB)' }
    Write-Host "PostgreSQL: $dbNames" -ForegroundColor Cyan
    if ($IncludeSeedTables) {
        Write-Host "Giu lai   : Chi 'flyway_schema_history' (xoa ca bang roles & notification_templates)." -ForegroundColor Yellow
    } else {
        Write-Host "Giu lai   : 'flyway_schema_history', 'roles', 'categories', 'notification_templates'." -ForegroundColor Green
    }
    Write-Host "Redis     : $(if ($doRedis) { 'FLUSHALL' } else { 'Bo qua' })" -ForegroundColor Cyan
    Write-Host "MinIO     : $(if ($IncludeMinio) { 'Xoa objects trong buckets (giu bucket)' } else { 'Giu nguyen (them -IncludeMinio neu muon xoa)' })" -ForegroundColor DarkGray
    Write-Host "RabbitMQ  : $(if ($IncludeRabbit) { 'Purge tat ca queues' } else { 'Giu nguyen (them -IncludeRabbit neu muon purge)' })" -ForegroundColor DarkGray
}

if (-not $Force -and -not $DryRun) {
    $confirm = Read-Host "`n[CANH BAO] Thao tac nay se XOA SACH du lieu da chon va KHONG THE HOAN TAC. Nhap 'RESET' de tiep tuc"
    if ($confirm -cne 'RESET') {
        Write-Host "[HUY] Da huy thao tac reset DB. Khong co du lieu nao bi xoa." -ForegroundColor Yellow
        exit 0
    }
}

# ----------------------------------------------------------------------
# MODE: VOLUMES (docker compose down -v)
# ----------------------------------------------------------------------
if ($Mode -eq 'volumes') {
    if (-not (Test-Path $infraDir)) {
        Write-Error "Khong tim thay thu muc lms-infrastructure tai: $infraDir"
        exit 1
    }

    if ($DryRun) {
        Write-Host "`n[DRY-RUN] Se chay 'docker compose ... down -v' tai $infraDir." -ForegroundColor Cyan
        exit 0
    }

    Push-Location $infraDir
    try {
        $overrideFile = Join-Path $infraDir 'docker-compose.override.yml'
        if (Test-Path $overrideFile) {
            & docker compose -f docker-compose.yml -f docker-compose.override.yml down -v
        } else {
            & docker compose -f docker-compose.yml down -v
        }
        if ($LASTEXITCODE -ne 0) {
            throw "docker compose down -v that bai (exit code $LASTEXITCODE)"
        }
        Write-Host "`n[OK] Da xoa toan bo Docker volumes. Chay '.\start-services.ps1' de tao lai DB sach va chay Flyway." -ForegroundColor Green
    } finally {
        Pop-Location
    }
    exit 0
}

# ----------------------------------------------------------------------
# MODE: TRUNCATE (giu schema Flyway & bang seed co ban)
# ----------------------------------------------------------------------
$hasErrors = $false

foreach ($db in $targetDbs) {
    $oldPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $running = (& docker inspect --format "{{.State.Running}}" $db.Container 2>$null)
    $inspectOk = ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = $oldPref

    if (-not $inspectOk -or $running -ne 'true') {
        Write-Warning "[SKIP] Container '$($db.Container)' chua chay. Hay bat ha tang truoc (.\start-services.ps1 -InfraOnly)."
        $hasErrors = $true
        continue
    }

    $keepList = if ($IncludeSeedTables) { @('flyway_schema_history') } else { $db.KeepTables }
    $keepSql = ($keepList | ForEach-Object { "'$_'" }) -join ', '

    $listSql = "SELECT tablename FROM pg_tables WHERE schemaname = 'public' AND tablename NOT IN ($keepSql) ORDER BY tablename;"
    $oldPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $tablesRaw = ($listSql | & docker exec -i $db.Container psql -U $db.User -d $db.Database -t -A 2>&1)
    $listExit = $LASTEXITCODE
    $ErrorActionPreference = $oldPref

    if ($listExit -ne 0) {
        Write-Warning "[FAIL] Khong truy van duoc $($db.Database): $($tablesRaw -join ' ')"
        $hasErrors = $true
        continue
    }

    $tables = @($tablesRaw | ForEach-Object { $_.ToString().Trim() } | Where-Object { $_ })

    if ($tables.Count -eq 0) {
        Write-Host "[EMPTY] $($db.Database) ($($db.Container)): Khong co bang du lieu nao can xoa." -ForegroundColor DarkGray
        continue
    }

    if ($DryRun) {
        Write-Host "[DRY-RUN] $($db.Database): Se TRUNCATE $($tables.Count) bang ($($tables -join ', ')); giu [$($keepList -join ', ')]." -ForegroundColor Cyan
        continue
    }

    $truncateSql = @"
DO `$`$
DECLARE
    stmt text;
BEGIN
    SELECT 'TRUNCATE TABLE ' || string_agg(format('%I.%I', schemaname, tablename), ', ') || ' RESTART IDENTITY CASCADE'
    INTO stmt
    FROM pg_tables
    WHERE schemaname = 'public'
      AND tablename NOT IN ($keepSql);

    IF stmt IS NOT NULL THEN
        EXECUTE stmt;
    END IF;
END `$`$;
"@

    $oldPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $execOut = ($truncateSql | & docker exec -i $db.Container psql -U $db.User -d $db.Database -v ON_ERROR_STOP=1 2>&1)
    $execExit = $LASTEXITCODE
    $ErrorActionPreference = $oldPref

    if ($execExit -ne 0) {
        Write-Warning "[FAIL] Loi khi reset $($db.Database): $($execOut -join ' ')"
        $hasErrors = $true
    } else {
        Write-Host "[RESET] $($db.Database): Da xoa sach $($tables.Count) bang (giu [$($keepList -join ', ')])." -ForegroundColor Green
    }
}

# Redis FLUSHALL
if ($doRedis) {
    $oldPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $redisRunning = (& docker inspect --format "{{.State.Running}}" redis 2>$null)
    $redisOk = ($LASTEXITCODE -eq 0 -and $redisRunning -eq 'true')
    $ErrorActionPreference = $oldPref

    if (-not $redisOk) {
        Write-Warning "[SKIP] Container 'redis' chua chay."
        $hasErrors = $true
    } elseif ($DryRun) {
        Write-Host "[DRY-RUN] Redis: Se chay FLUSHALL." -ForegroundColor Cyan
    } else {
        $redisPass = Get-EnvOrDefault $envMap 'REDIS_PASSWORD' 'redis_secure_pass_2026'
        $oldPref = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $redisOut = (& docker exec -e "REDISCLI_AUTH=$redisPass" redis redis-cli FLUSHALL 2>&1)
        $redisExit = $LASTEXITCODE
        $ErrorActionPreference = $oldPref
        if ($redisExit -ne 0) {
            Write-Warning "[FAIL] Redis FLUSHALL that bai: $($redisOut -join ' ')"
            $hasErrors = $true
        } else {
            Write-Host "[RESET] Redis: FLUSHALL thanh cong ($($redisOut -join ' '))." -ForegroundColor Green
        }
    }
}

# Tuy chon MinIO (-IncludeMinio)
if ($IncludeMinio) {
    $oldPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $minioRunning = (& docker inspect --format "{{.State.Running}}" minio 2>$null)
    $minioOk = ($LASTEXITCODE -eq 0 -and $minioRunning -eq 'true')
    $ErrorActionPreference = $oldPref

    $bucketsRaw = Get-EnvOrDefault $envMap 'MINIO_DEFAULT_BUCKETS' 'lms-media,lms-docs'
    $buckets = @($bucketsRaw -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })

    if (-not $minioOk) {
        Write-Warning "[SKIP] Container 'minio' chua chay."
        $hasErrors = $true
    } elseif ($DryRun) {
        Write-Host "[DRY-RUN] MinIO: Se xoa toan bo objects trong buckets [$($buckets -join ', ')] (giu nguyen buckets)." -ForegroundColor Cyan
    } else {
        $minioUser = Get-EnvOrDefault $envMap 'MINIO_ROOT_USER' 'lms_minio_admin'
        $minioPass = Get-EnvOrDefault $envMap 'MINIO_ROOT_PASSWORD' 'lms_minio_secure_pass_2026'
        $bucketLoop = ($buckets | ForEach-Object { "mc rm --recursive --force reset_local/$_ >/dev/null 2>&1 || true" }) -join '; '
        $mcCmd = 'mc alias set reset_local http://127.0.0.1:9000 "$MINIO_ROOT_USER_TMP" "$MINIO_ROOT_PASS_TMP" >/dev/null && ' + $bucketLoop
        $oldPref = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $minioOut = (& docker exec -e "MINIO_ROOT_USER_TMP=$minioUser" -e "MINIO_ROOT_PASS_TMP=$minioPass" minio /bin/sh -c $mcCmd 2>&1)
        $minioExit = $LASTEXITCODE
        $ErrorActionPreference = $oldPref
        if ($minioExit -ne 0) {
            Write-Warning "[FAIL] Loi khi don MinIO: $($minioOut -join ' ')"
            $hasErrors = $true
        } else {
            Write-Host "[RESET] MinIO: Da xoa sach objects trong buckets [$($buckets -join ', ')]." -ForegroundColor Green
        }
    }
}

# Tuy chon RabbitMQ (-IncludeRabbit)
if ($IncludeRabbit) {
    $oldPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $rabbitRunning = (& docker inspect --format "{{.State.Running}}" rabbitmq 2>$null)
    $rabbitOk = ($LASTEXITCODE -eq 0 -and $rabbitRunning -eq 'true')
    $ErrorActionPreference = $oldPref

    if (-not $rabbitOk) {
        Write-Warning "[SKIP] Container 'rabbitmq' chua chay."
        $hasErrors = $true
    } elseif ($DryRun) {
        Write-Host "[DRY-RUN] RabbitMQ: Se purge toan bo queues co tin nhan ton." -ForegroundColor Cyan
    } else {
        $oldPref = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $qLines = (& docker exec rabbitmq rabbitmqctl list_queues -q name 2>&1)
        $qExit = $LASTEXITCODE
        $ErrorActionPreference = $oldPref
        if ($qExit -ne 0) {
            Write-Warning "[FAIL] Khong lay duoc danh sach queue RabbitMQ: $($qLines -join ' ')"
            $hasErrors = $true
        } else {
            $queues = @($qLines | ForEach-Object { $_.ToString().Trim() } | Where-Object { $_ })
            $purged = 0
            foreach ($q in $queues) {
                $oldPref = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
                & docker exec rabbitmq rabbitmqctl purge_queue $q *> $null
                if ($LASTEXITCODE -eq 0) { $purged++ }
                $ErrorActionPreference = $oldPref
            }
            Write-Host "[RESET] RabbitMQ: Da purge $purged/$($queues.Count) queues." -ForegroundColor Green
        }
    }
}

Write-Host "======================================================================" -ForegroundColor DarkGray
if (-not $DryRun) {
    $aiUp = Get-NetTCPConnection -LocalPort 8087 -State Listen -ErrorAction SilentlyContinue
    if ($aiUp) {
        Write-Host "[TIP] AI Service (:8087) dang chay va co cache/telemetry trong RAM. Neu muon xoa sach hoan toan, hay restart lai AI Service (.\stop-services.ps1 -> .\start-services.ps1)." -ForegroundColor Yellow
    }
}

if ($hasErrors) {
    Write-Warning "Hoan tat voi mot so canh bao o tren."
    exit 1
}

Write-Host "[DONE] Hoan tat reset CSDL!" -ForegroundColor Green
exit 0
