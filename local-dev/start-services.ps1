# ======================================================================
# PowerShell Script: Khoi chay Ha tang Docker, Microservices,
# AI Recommendation Service, API Gateway va Frontend BrainZone LMS.
# Ho tro:
#   - Tu dong nhan dien thu muc goc workspace (du dat o root hay trong lms-infrastructure\local-dev)
#   - Tu dong nhan dien ca 2 ten thu muc AI: recommendation-service va ai-service
#   - Che do kiem tra moi truong truoc khi chay: -CheckOnly
#   - Che do toi uu RAM cho may 8GB: -Profile thanh -LowRam
#   - Chon chay le tung nhom service: -Only auth,course,gateway,web
# ======================================================================
param(
    [ValidateSet('full', 'thanh', 'phi', 'ka')]
    [string]$Profile = 'full',
    [string[]]$Only,
    [switch]$LowRam,
    [switch]$CheckOnly,
    [switch]$InfraOnly,
    [switch]$SkipFrontend,
    [switch]$SkipCommonBuild,
    [switch]$SkipRecommendation,
    [switch]$SeparateWindows,
    [switch]$Background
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

$scriptDir = $PSScriptRoot
if (-not $scriptDir) { $scriptDir = (Get-Location).Path }
$root = Resolve-WorkspaceRoot -StartDir $scriptDir

function Resolve-AiServiceDir {
    param([string]$WorkspaceRoot)
    foreach ($candidate in @('recommendation-service', 'ai-service')) {
        $p = Join-Path $WorkspaceRoot $candidate
        if (Test-Path (Join-Path $p 'requirements.txt')) {
            return $p
        }
    }
    foreach ($candidate in @('recommendation-service', 'ai-service')) {
        $p = Join-Path $WorkspaceRoot $candidate
        if (Test-Path $p) {
            return $p
        }
    }
    return $null
}

function Resolve-PythonRuntime {
    param([string]$AiDir)
    if ($AiDir) {
        $venvPy = Join-Path $AiDir '.venv\Scripts\python.exe'
        if (Test-Path $venvPy) {
            return @{ Exe = $venvPy; Prefix = ''; Display = $venvPy }
        }
    }

    $pyCmd = Get-Command python -ErrorAction SilentlyContinue
    if ($pyCmd -and ($pyCmd.Source -notlike '*\WindowsApps\python.exe')) {
        $oldPref = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $verOut = (& python --version 2>&1) | Out-String
            if ($LASTEXITCODE -eq 0 -and $verOut -match 'Python\s+3\.') {
                return @{ Exe = 'python'; Prefix = ''; Display = "$($verOut.Trim()) ($($pyCmd.Source))" }
            }
        } finally {
            $ErrorActionPreference = $oldPref
        }
    }

    $pyLauncher = Get-Command py -ErrorAction SilentlyContinue
    if ($pyLauncher) {
        $oldPref = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $verOut = (& py -3 --version 2>&1) | Out-String
            if ($LASTEXITCODE -eq 0 -and $verOut -match 'Python\s+3\.') {
                return @{ Exe = 'py'; Prefix = '-3'; Display = "$($verOut.Trim()) (py -3)" }
            }
        } finally {
            $ErrorActionPreference = $oldPref
        }
    }

    return $null
}

function Get-MavenJavaInfo {
    $mvnCmd = Get-Command mvn -ErrorAction SilentlyContinue
    if (-not $mvnCmd) {
        return @{ Installed = $false; JavaMajor = 0; MavenVersion = ''; JavaLine = '' }
    }
    $oldPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $out = (& mvn -version 2>&1) | Out-String
        $mvnVer = ''
        if ($out -match 'Apache Maven\s+([0-9\.]+)') { $mvnVer = $Matches[1] }
        $javaLine = ''
        $javaMajor = 0
        if ($out -match 'Java version:\s*([^\r\n]+)') {
            $javaLine = $Matches[1].Trim()
            if ($javaLine -match '^(\d+)') {
                $javaMajor = [int]$Matches[1]
            }
        }
        return @{ Installed = $true; JavaMajor = $javaMajor; MavenVersion = $mvnVer; JavaLine = $javaLine }
    } finally {
        $ErrorActionPreference = $oldPref
    }
}

function Get-PortOwnerInfo {
    param([int]$Port)
    $conn = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $conn) { return $null }
    $procName = 'unknown'
    try {
        $p = Get-Process -Id $conn.OwningProcess -ErrorAction Stop
        $procName = $p.ProcessName
    } catch { }
    return @{ Port = $Port; Pid = $conn.OwningProcess; Name = $procName }
}

function Test-PortListening {
    param([int]$Port)
    $conn = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
    return [bool]$conn
}

function Test-IsDockerOwner {
    param([string]$ProcessName)
    return ($ProcessName -in @('com.docker.backend', 'vpnkit', 'wslrelay', 'docker', 'docker-proxy', 'Docker Desktop'))
}

function Test-OverrideHasDuplicateRedis {
    param([string]$OverridePath)
    if (-not (Test-Path $OverridePath)) { return $false }
    $content = Get-Content -Path $OverridePath -Raw -ErrorAction SilentlyContinue
    if (-not $content) { return $false }
    return ($content -match '(?m)^\s{2}redis\s*:')
}

function Assert-ToolInstalled {
    param([string]$CommandName, [string]$FriendlyName)
    if (-not (Get-Command $CommandName -ErrorAction SilentlyContinue)) {
        Write-Error "Khong tim thay '$CommandName' ($FriendlyName) trong PATH. Vui long cai dat truoc khi chay script."
        exit 1
    }
}

function Copy-TemplateIfMissing {
    param([string]$SourcePath, [string]$TargetPath, [string]$Label)
    if (-not (Test-Path $TargetPath) -and (Test-Path $SourcePath)) {
        Copy-Item -Path $SourcePath -Destination $TargetPath
        Write-Host "[INIT] Da tao $Label tu file mau." -ForegroundColor Cyan
    }
}

function Wait-DockerContainerHealthy {
    param(
        [string[]]$Containers,
        [int]$TimeoutSeconds = 120
    )
    if (-not $Containers -or $Containers.Count -eq 0) { return $true }
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    $oldPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        while ((Get-Date) -lt $deadline) {
            $pending = @()
            foreach ($name in $Containers) {
                $status = (& docker inspect --format "{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}" $name 2>$null)
                if ($LASTEXITCODE -ne 0 -or ($status -ne 'healthy' -and $status -ne 'running')) {
                    $pending += "$name($status)"
                }
            }
            if ($pending.Count -eq 0) {
                return $true
            }
            Write-Host "  Dang cho container healthy: $($pending -join ', ')..." -ForegroundColor DarkGray
            Start-Sleep -Seconds 3
        }
        return $false
    } finally {
        $ErrorActionPreference = $oldPref
    }
}

function Build-ServiceEncodedCommand {
    param(
        [string]$Title,
        [hashtable]$EnvVars,
        [string]$RunCommand
    )
    $envLines = foreach ($k in ($EnvVars.Keys | Sort-Object)) {
        $v = [string]$EnvVars[$k]
        $escaped = $v.Replace("'", "''")
        "`$env:$k = '$escaped'"
    }
    $envScript = $envLines -join '; '
    $safeTitle = $Title.Replace("'", "''")
    $fullCommand = "[Console]::OutputEncoding = [System.Text.Encoding]::UTF8; `$host.ui.RawUI.WindowTitle = '$safeTitle'; $envScript; Write-Host '=== $safeTitle ===' -ForegroundColor Cyan; $RunCommand"
    $bytes = [System.Text.Encoding]::Unicode.GetBytes($fullCommand)
    return [Convert]::ToBase64String($bytes)
}

function Resolve-ServiceAlias {
    param([string]$Alias)
    switch ($Alias.Trim().ToLower()) {
        'auth'                   { return 'auth-service' }
        'auth-service'           { return 'auth-service' }
        'course'                 { return 'course-service' }
        'course-service'         { return 'course-service' }
        'enrollment'             { return 'enrollment-service' }
        'enrollment-service'     { return 'enrollment-service' }
        'assessment'             { return 'assessment-service' }
        'assessment-service'     { return 'assessment-service' }
        'community'              { return 'community-service' }
        'community-service'      { return 'community-service' }
        'notification'           { return 'notification-service' }
        'notification-service'   { return 'notification-service' }
        'gateway'                { return 'lms-api-gateway' }
        'api-gateway'            { return 'lms-api-gateway' }
        'lms-api-gateway'        { return 'lms-api-gateway' }
        'ai'                     { return 'recommendation-service' }
        'ai-service'             { return 'recommendation-service' }
        'recommend'              { return 'recommendation-service' }
        'recommendation'         { return 'recommendation-service' }
        'recommendation-service' { return 'recommendation-service' }
        'web'                    { return 'brainzone-web' }
        'frontend'               { return 'brainzone-web' }
        'brainzone-web'          { return 'brainzone-web' }
        default                  { return $null }
    }
}

# ----------------------------------------------------------------------
# 0. Xac dinh tap service & container Docker can chay theo Profile / -Only
# ----------------------------------------------------------------------
$aiDir = Resolve-AiServiceDir -WorkspaceRoot $root
$aiFolderName = if ($aiDir) { Split-Path -Path $aiDir -Leaf } else { 'recommendation-service / ai-service' }

$selectedKeys = @()
$customOnlyUsed = $false

if ($Only -and $Only.Count -gt 0) {
    $customOnlyUsed = $true
    foreach ($raw in $Only) {
        foreach ($part in ($raw -split ',')) {
            $token = $part.Trim()
            if (-not $token) { continue }
            $resolved = Resolve-ServiceAlias -Alias $token
            if (-not $resolved) {
                Write-Error "Ten service khong hop le trong -Only: '$token'. Hop le: auth, course, enrollment, assessment, community, notification, gateway, ai, web."
                exit 1
            }
            if ($selectedKeys -notcontains $resolved) {
                $selectedKeys += $resolved
            }
        }
    }
} else {
    switch ($Profile) {
        'full' {
            $selectedKeys = @(
                'auth-service', 'course-service', 'enrollment-service',
                'assessment-service', 'community-service', 'notification-service',
                'lms-api-gateway', 'recommendation-service', 'brainzone-web'
            )
        }
        'thanh' {
            # Che do nhe cho may 8GB (Enrollment + Assessment + Hoc/Quiz/Chung chi)
            $selectedKeys = @(
                'auth-service', 'course-service', 'enrollment-service',
                'assessment-service', 'lms-api-gateway', 'brainzone-web'
            )
        }
        'phi' {
            # Che do cho Phi (Auth + Notification + Gateway + AI + Web)
            $selectedKeys = @(
                'auth-service', 'course-service', 'notification-service',
                'lms-api-gateway', 'recommendation-service', 'brainzone-web'
            )
        }
        'ka' {
            # Che do cho Ka (Course + Community + AI Recommend + Notification/Mailpit + phu thuoc Auth/Enrollment/Gateway/Web)
            $selectedKeys = @(
                'auth-service', 'course-service', 'enrollment-service',
                'community-service', 'notification-service', 'lms-api-gateway',
                'recommendation-service', 'brainzone-web'
            )
        }
    }
}

if ($SkipRecommendation) {
    $selectedKeys = @($selectedKeys | Where-Object { $_ -ne 'recommendation-service' })
}
if ($SkipFrontend) {
    $selectedKeys = @($selectedKeys | Where-Object { $_ -ne 'brainzone-web' })
}

# Map Docker containers theo tap service da chon
$composeServices = @()
$needMailpit = $false
$useAllCompose = $false

if ($InfraOnly) {
    if ($Profile -eq 'thanh') {
        $composeServices = @('postgres_auth', 'postgres_course', 'postgres_enrollment', 'postgres_assessment', 'redis', 'rabbitmq', 'minio', 'minio_init')
        $needMailpit = $false
    } elseif ($Profile -eq 'ka') {
        $composeServices = @('postgres_auth', 'postgres_course', 'postgres_community', 'postgres_enrollment', 'postgres_notification', 'postgres_recommendation', 'redis', 'rabbitmq', 'minio', 'minio_init')
        $needMailpit = $true
    } else {
        $useAllCompose = $true
        $needMailpit = $true
    }
} elseif (-not $customOnlyUsed -and ($Profile -eq 'full' -or $Profile -eq 'phi')) {
    $useAllCompose = $true
    $needMailpit = $true
} elseif (-not $customOnlyUsed -and $Profile -eq 'thanh') {
    $composeServices = @('postgres_auth', 'postgres_course', 'postgres_enrollment', 'postgres_assessment', 'redis', 'rabbitmq', 'minio', 'minio_init')
    $needMailpit = $false
} elseif (-not $customOnlyUsed -and $Profile -eq 'ka') {
    $composeServices = @('postgres_auth', 'postgres_course', 'postgres_community', 'postgres_enrollment', 'postgres_notification', 'postgres_recommendation', 'redis', 'rabbitmq', 'minio', 'minio_init')
    $needMailpit = $true
} else {
    $dockerMap = @{
        'auth-service'           = @('postgres_auth', 'redis', 'rabbitmq')
        'course-service'         = @('postgres_course', 'redis', 'rabbitmq', 'minio', 'minio_init')
        'enrollment-service'     = @('postgres_enrollment', 'redis', 'rabbitmq', 'minio', 'minio_init')
        'assessment-service'     = @('postgres_assessment', 'redis', 'rabbitmq')
        'community-service'      = @('postgres_community', 'redis', 'rabbitmq')
        'notification-service'   = @('postgres_notification', 'redis', 'rabbitmq')
        'recommendation-service' = @('postgres_recommendation', 'postgres_course', 'postgres_enrollment', 'postgres_community', 'postgres_auth', 'redis', 'rabbitmq')
    }
    foreach ($k in $selectedKeys) {
        if ($dockerMap.ContainsKey($k)) {
            foreach ($c in $dockerMap[$k]) {
                if ($composeServices -notcontains $c) { $composeServices += $c }
            }
        }
        if ($k -eq 'notification-service') { $needMailpit = $true }
    }
}

$needJava = ($selectedKeys | Where-Object { $_ -in @('auth-service','course-service','enrollment-service','assessment-service','community-service','notification-service','lms-api-gateway') }).Count -gt 0
$needWeb = ($selectedKeys -contains 'brainzone-web')
$needAi = ($selectedKeys -contains 'recommendation-service')

# Lay thong tin RAM may
$totalRamGb = 0
try {
    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    $totalRamGb = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
} catch { }

# ----------------------------------------------------------------------
# CHE DO KIEM TRA MOI TRUONG (-CheckOnly)
# ----------------------------------------------------------------------
if ($CheckOnly) {
    Write-Host "======================================================================" -ForegroundColor Cyan
    Write-Host "         KIEM TRA MOI TRUONG BRAINZONE LMS (PREFLIGHT CHECK)" -ForegroundColor Cyan
    Write-Host "======================================================================" -ForegroundColor Cyan
    Write-Host "Workspace root : $root"
    Write-Host "Profile kiem tra: $Profile"
    if ($totalRamGb -gt 0) {
        Write-Host "RAM he thong   : $totalRamGb GB"
        if ($totalRamGb -le 10) {
            Write-Host "  [TIP] May RAM <= 10GB -> Khuyen nghi chay bang 'start-services-8gb.bat' (-Profile thanh -LowRam)." -ForegroundColor Yellow
            $wslCfg = Join-Path $env:USERPROFILE '.wslconfig'
            if (Test-Path $wslCfg) {
                Write-Host "  [OK]  Da co file $wslCfg." -ForegroundColor Green
            } else {
                Write-Host "  [TIP] Chua co $wslCfg -> Nen tao file voi memory=2GB de Docker khong an het RAM Windows." -ForegroundColor Yellow
            }
        } else {
            Write-Host "  [OK]  Du RAM de chay full stack ('start-services.bat')." -ForegroundColor Green
        }
    }

    $errors = 0
    $warnings = 0

    Write-Host "`n[1/4] Kiem tra cong cu (Tools)..." -ForegroundColor Yellow
    if (Get-Command docker -ErrorAction SilentlyContinue) {
        $oldPref = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        & docker info *> $null
        $dockerOk = ($LASTEXITCODE -eq 0)
        $ErrorActionPreference = $oldPref
        if ($dockerOk) {
            Write-Host "  [OK]   Docker Desktop dang chay." -ForegroundColor Green
        } else {
            Write-Host "  [FAIL] Da cai Docker nhung Docker Desktop CHUA MO." -ForegroundColor Red
            $errors++
        }
    } else {
        Write-Host "  [FAIL] Khong tim thay 'docker' trong PATH." -ForegroundColor Red
        $errors++
    }

    $mvnInfo = Get-MavenJavaInfo
    if ($mvnInfo.Installed) {
        if ($mvnInfo.JavaMajor -ge 21) {
            Write-Host "  [OK]   Maven $($mvnInfo.MavenVersion) dang dung Java $($mvnInfo.JavaLine)." -ForegroundColor Green
        } else {
            Write-Host "  [FAIL] Maven $($mvnInfo.MavenVersion) dang dung Java $($mvnInfo.JavaLine) -> YEU CAU JDK 21+ (kiem tra JAVA_HOME)." -ForegroundColor Red
            $errors++
        }
    } else {
        Write-Host "  [FAIL] Khong tim thay 'mvn' (Apache Maven) trong PATH." -ForegroundColor Red
        $errors++
    }

    if ((Get-Command node -ErrorAction SilentlyContinue) -and (Get-Command npm -ErrorAction SilentlyContinue)) {
        $oldPref = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        $nodeVer = (& node -v 2>$null)
        $ErrorActionPreference = $oldPref
        Write-Host "  [OK]   Node.js $nodeVer & npm da san sang." -ForegroundColor Green
    } else {
        Write-Host "  [FAIL] Khong tim thay Node.js hoac npm trong PATH." -ForegroundColor Red
        $errors++
    }

    $pyRt = Resolve-PythonRuntime -AiDir $aiDir
    if ($pyRt) {
        Write-Host "  [OK]   Python 3: $($pyRt.Display)" -ForegroundColor Green
    } else {
        if ($aiDir) {
            Write-Host "  [WARN] Chua tim thay Python 3 that (se bo qua AI service hoac can cai Python 3.11+)." -ForegroundColor Yellow
            $warnings++
        } else {
            Write-Host "  [INFO] Chua cai Python 3 (khong bat buoc neu chay che do 8GB / -SkipRecommendation)." -ForegroundColor DarkGray
        }
    }

    if (Get-Command wt.exe -ErrorAction SilentlyContinue) {
        Write-Host "  [OK]   Co Windows Terminal (wt.exe) -> Gop gon vao 1 cua so nhieu tab." -ForegroundColor Green
    } else {
        Write-Host "  [INFO] Khong co Windows Terminal (wt.exe) -> Se tu mo cua so PowerShell rieng." -ForegroundColor DarkGray
    }

    Write-Host "`n[2/4] Kiem tra cac thu muc Repo..." -ForegroundColor Yellow
    $expectedDirs = @(
        'lms-infrastructure', 'lms-common', 'auth-service', 'course-service',
        'enrollment-service', 'assessment-service', 'community-service',
        'notification-service', 'lms-api-gateway', 'brainzone-web', 'brainzone-mobile'
    )
    foreach ($d in $expectedDirs) {
        $fullD = Join-Path $root $d
        if (Test-Path $fullD) {
            Write-Host "  [OK]   $d" -ForegroundColor Green
        } else {
            Write-Host "  [WARN] Thieu thu muc: $d" -ForegroundColor Yellow
            $warnings++
        }
    }
    if ($aiDir) {
        Write-Host "  [OK]   AI Repo: $aiFolderName" -ForegroundColor Green
    } else {
        Write-Host "  [WARN] Chua thay thu muc AI (recommendation-service hoac ai-service)." -ForegroundColor Yellow
        $warnings++
    }

    Write-Host "`n[3/4] Kiem tra file cau hinh Docker..." -ForegroundColor Yellow
    $overridePath = Join-Path $root 'lms-infrastructure\docker-compose.override.yml'
    if (Test-Path $overridePath) {
        if (Test-OverrideHasDuplicateRedis -OverridePath $overridePath) {
            Write-Host "  [FAIL] lms-infrastructure\docker-compose.override.yml bi TRUNG cong redis 6379!" -ForegroundColor Red
            Write-Host "         -> Xoa file nay de script copy lai tu .example moi, hoac xoa block 'redis:' trong file." -ForegroundColor Red
            $errors++
        } else {
            Write-Host "  [OK]   lms-infrastructure\docker-compose.override.yml hop le." -ForegroundColor Green
        }
    } else {
        Write-Host "  [INFO] Chua co docker-compose.override.yml (se tu copy tu .example khi chay)." -ForegroundColor Cyan
    }

    Write-Host "`n[4/4] Kiem tra xung dot cong (Ports)..." -ForegroundColor Yellow
    $infraPorts = @(
        @{ Port = 5432; Label = 'postgres_auth' },
        @{ Port = 5433; Label = 'postgres_course' },
        @{ Port = 5434; Label = 'postgres_community' },
        @{ Port = 5435; Label = 'postgres_enrollment' },
        @{ Port = 5436; Label = 'postgres_assessment' },
        @{ Port = 5437; Label = 'postgres_notification' },
        @{ Port = 6379; Label = 'redis' },
        @{ Port = 5672; Label = 'rabbitmq' },
        @{ Port = 9000; Label = 'minio' },
        @{ Port = 1025; Label = 'mailpit' }
    )
    foreach ($ip in $infraPorts) {
        $owner = Get-PortOwnerInfo -Port $ip.Port
        if (-not $owner) {
            Write-Host "  [FREE] Cong $($ip.Port) ($($ip.Label))" -ForegroundColor DarkGray
        } elseif (Test-IsDockerOwner -ProcessName $owner.Name) {
            Write-Host "  [OK]   Cong $($ip.Port) ($($ip.Label)) dang chay trong Docker ($($owner.Name))." -ForegroundColor Green
        } else {
            Write-Host "  [WARN] Cong $($ip.Port) ($($ip.Label)) bi chiem boi '$($owner.Name)' (PID $($owner.Pid)) ngoai Docker!" -ForegroundColor Yellow
            $warnings++
        }
    }

    $appPorts = @(5173, 8080, 8081, 8082, 8083, 8084, 8085, 8086, 8087)
    $busyApps = @()
    foreach ($ap in $appPorts) {
        $owner = Get-PortOwnerInfo -Port $ap
        if ($owner) { $busyApps += "$ap($($owner.Name))" }
    }
    if ($busyApps.Count -gt 0) {
        Write-Host "  [INFO] Cac cong App dang hoat dong: $($busyApps -join ', ')" -ForegroundColor Cyan
    } else {
        Write-Host "  [FREE] Tat ca cong App (5173, 8080..8087) deu dang trong." -ForegroundColor DarkGray
    }

    Write-Host "`n======================================================================" -ForegroundColor Cyan
    if ($errors -eq 0) {
        Write-Host "KET QUA: SAN SANG CHAY! ($warnings canh bao nhe)" -ForegroundColor Green
        exit 0
    } else {
        Write-Host "KET QUA: CO $errors LOI CAN XU LY TRUOC KHI CHAY ($warnings canh bao)." -ForegroundColor Red
        exit 1
    }
}

# ----------------------------------------------------------------------
# BANNER KHOI CHAY
# ----------------------------------------------------------------------
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "        KHOI DONG HE THONG BRAINZONE LMS (DEV LOCAL - WINDOWS)" -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "Workspace : $root" -ForegroundColor DarkGray
Write-Host "Profile   : $(if ($customOnlyUsed) { 'custom (-Only)' } else { $Profile }) | LowRam: $($LowRam.IsPresent) | RAM may: $totalRamGb GB" -ForegroundColor DarkGray

if ($totalRamGb -gt 0 -and $totalRamGb -le 10 -and -not $LowRam -and -not $InfraOnly -and $Profile -eq 'full' -and -not $customOnlyUsed) {
    Write-Warning "May ban co $totalRamGb GB RAM nhung dang chay Profile 'full' khong co -LowRam. Neu bi lag/treo, hay tat va dung 'start-services-8gb.bat' (-Profile thanh -LowRam)."
}

# Kiem tra cac cong cu can thiet
$needDocker = $useAllCompose -or ($composeServices.Count -gt 0) -or $needMailpit
if ($needDocker) {
    Assert-ToolInstalled -CommandName 'docker' -FriendlyName 'Docker Desktop'
}
if (-not $InfraOnly) {
    if ($needJava) {
        $mvnInfo = Get-MavenJavaInfo
        if (-not $mvnInfo.Installed) {
            Write-Error "Khong tim thay 'mvn' (Apache Maven) trong PATH. Vui long cai dat truoc khi chay script."
            exit 1
        }
        if ($mvnInfo.JavaMajor -gt 0 -and $mvnInfo.JavaMajor -lt 21) {
            Write-Error "Maven dang dung Java $($mvnInfo.JavaLine), trong khi du an yeu cau JDK 21+. Vui long cap nhat JAVA_HOME tro toi JDK 21+."
            exit 1
        }
    }
    if ($needAi) {
        if (-not $aiDir) {
            Write-Warning "[SKIP] Khong tim thay thu muc AI (recommendation-service hoac ai-service) -> Tu dong bo qua AI Service."
            $selectedKeys = @($selectedKeys | Where-Object { $_ -ne 'recommendation-service' })
            $needAi = $false
        } else {
            $pyRuntime = Resolve-PythonRuntime -AiDir $aiDir
            if (-not $pyRuntime) {
                Write-Warning "[SKIP] Khong tim thay Python 3 hop le trong PATH -> Tu dong bo qua AI Service (Web van chay voi fallback)."
                $selectedKeys = @($selectedKeys | Where-Object { $_ -ne 'recommendation-service' })
                $needAi = $false
            }
        }
    }
    if ($needWeb) {
        Assert-ToolInstalled -CommandName 'node' -FriendlyName 'Node.js'
        Assert-ToolInstalled -CommandName 'npm' -FriendlyName 'npm'
    }
}

# Tu dong tao file cau hinh local tu ban mau neu teammate moi clone repo ve
Copy-TemplateIfMissing -SourcePath "$root\lms-infrastructure\.env.example" -TargetPath "$root\lms-infrastructure\.env" -Label 'lms-infrastructure\.env'
Copy-TemplateIfMissing -SourcePath "$root\lms-infrastructure\docker-compose.override.yml.example" -TargetPath "$root\lms-infrastructure\docker-compose.override.yml" -Label 'lms-infrastructure\docker-compose.override.yml'
Copy-TemplateIfMissing -SourcePath "$root\brainzone-web\.env.example" -TargetPath "$root\brainzone-web\.env" -Label 'brainzone-web\.env'

# ----------------------------------------------------------------------
# 1. Kiem tra Docker & Khoi dong Ha tang
# ----------------------------------------------------------------------
if ($needDocker) {
    Write-Host "`n[1/4] Khoi dong Ha tang Docker..." -ForegroundColor Yellow

    $overrideFile = "$root\lms-infrastructure\docker-compose.override.yml"
    if (Test-OverrideHasDuplicateRedis -OverridePath $overrideFile) {
        Write-Warning "Phat hien file docker-compose.override.yml cu bi trung cong redis 6379 -> Tu dong tao lai tu ban mau chuan."
        Copy-Item -Path "$root\lms-infrastructure\docker-compose.override.yml.example" -Destination $overrideFile -Force
    }

    $oldPref = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & docker info *> $null
    $dockerExit = $LASTEXITCODE
    $ErrorActionPreference = $oldPref
    if ($dockerExit -ne 0) {
        Write-Error "Docker Desktop chua chay. Vui long mo Docker Desktop roi chay lai script."
        exit 1
    }

    # Canh bao neu cong PostgreSQL bi ung dung ngoai Docker chiem (vi du PostgreSQL cai san tren Windows)
    $dbPortCheck = @{
        'postgres_auth'           = 5432
        'postgres_course'         = 5433
        'postgres_community'      = 5434
        'postgres_enrollment'     = 5435
        'postgres_assessment'     = 5436
        'postgres_notification'   = 5437
        'postgres_recommendation' = 5438
    }
    foreach ($dbName in $dbPortCheck.Keys) {
        if ($useAllCompose -or ($composeServices -contains $dbName)) {
            $owner = Get-PortOwnerInfo -Port $dbPortCheck[$dbName]
            if ($owner -and -not (Test-IsDockerOwner -ProcessName $owner.Name)) {
                Write-Warning "Cong $($dbPortCheck[$dbName]) ($dbName) dang bi chiem boi '$($owner.Name)' (PID $($owner.Pid)) ngoai Docker! Container $dbName co the khong khoi dong duoc."
            }
        }
    }

    Push-Location "$root\lms-infrastructure"
    try {
        if ($useAllCompose) {
            & docker compose -f docker-compose.yml -f docker-compose.override.yml up -d
        } elseif ($composeServices.Count -gt 0) {
            Write-Host "  Chi bat cac container can thiet: $($composeServices -join ', ')" -ForegroundColor Cyan
            & docker compose -f docker-compose.yml -f docker-compose.override.yml up -d @composeServices
        }
        if ($LASTEXITCODE -ne 0) {
            throw "docker compose up that bai (exit code $LASTEXITCODE)"
        }
    } finally {
        Pop-Location
    }

    if ($needMailpit) {
        $oldPref = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        $mailpitExists = (& docker ps -a --filter "name=^/mailpit$" --format "{{.Names}}" 2>$null)
        if (-not $mailpitExists) {
            Write-Host "  Tao va chay container mailpit (:1025 / :8025)..." -ForegroundColor Cyan
            & docker run -d --name mailpit -p 1025:1025 -p 8025:8025 axllent/mailpit | Out-Null
        } else {
            $mailpitRunning = (& docker inspect --format "{{.State.Running}}" mailpit 2>$null)
            if ($mailpitRunning -ne 'true') {
                Write-Host "  Khoi dong lai container mailpit..." -ForegroundColor Cyan
                & docker start mailpit | Out-Null
            }
        }
        $ErrorActionPreference = $oldPref
    }

    $containersToWait = @()
    if ($useAllCompose) {
        $containersToWait = @(
            'postgres_auth', 'postgres_course', 'postgres_community',
            'postgres_enrollment', 'postgres_assessment', 'postgres_notification',
            'postgres_recommendation', 'redis', 'rabbitmq', 'minio'
        )
    } else {
        $containersToWait = @($composeServices | Where-Object { $_ -ne 'minio_init' })
    }

    if (-not (Wait-DockerContainerHealthy -Containers $containersToWait -TimeoutSeconds 120)) {
        Write-Warning "Mot so container ha tang chua bao healthy sau 120s. Kiem tra bang 'docker ps'."
    } else {
        Write-Host "[OK] Ha tang Docker can thiet da san sang ($($containersToWait.Count) container)." -ForegroundColor Green
    }
} else {
    Write-Host "`n[1/4] Bo qua Docker (khong can DB/broker cho tap service da chon)." -ForegroundColor DarkGray
}

if ($InfraOnly) {
    Write-Host "`n[DONE] Da bat xong ha tang Docker (-InfraOnly)." -ForegroundColor Cyan
    exit 0
}

# ----------------------------------------------------------------------
# 2. Cai dat lms-common vao Maven local (~/.m2)
# ----------------------------------------------------------------------
if ($needJava -and -not $SkipCommonBuild -and (Test-Path "$root\lms-common\pom.xml")) {
    Write-Host "`n[2/4] Build & install lms-common vao local Maven repository..." -ForegroundColor Yellow
    Push-Location "$root\lms-common"
    $prevMavenOpts = $env:MAVEN_OPTS
    try {
        if ($LowRam) { $env:MAVEN_OPTS = '-Xms64m -Xmx256m' }
        & mvn -q install -DskipTests
        if ($LASTEXITCODE -ne 0) {
            throw "Build lms-common that bai!"
        }
        Write-Host "[OK] lms-common da san sang trong ~/.m2." -ForegroundColor Green
    } finally {
        $env:MAVEN_OPTS = $prevMavenOpts
        Pop-Location
    }
} else {
    Write-Host "`n[2/4] Bo qua buoc build lms-common." -ForegroundColor DarkGray
}

# ----------------------------------------------------------------------
# 3. Danh sach cau hinh cac Microservices + AI + Gateway + Frontend
# ----------------------------------------------------------------------
$jwtSecret = '404E635266556A586E3272357538782F413F4428472B4B6250645367566B5970'
$mvnRunCmd = if ($LowRam) {
    'mvn "-Dspring-boot.run.jvmArguments=-Xms64m -Xmx224m -XX:+UseSerialGC" spring-boot:run'
} else {
    'mvn spring-boot:run'
}

$allSpecs = @(
    @{
        Key = 'auth-service'
        Title = 'Auth :8081'
        WorkingDir = "$root\auth-service"
        Port = 8081
        IsJava = $true
        EnvVars = @{
            SERVER_PORT = '8081'
            SPRING_PROFILES_ACTIVE = 'local'
            AUTH_DB_HOST = 'localhost'
            AUTH_DB_PORT = '5432'
            AUTH_DB_NAME = 'auth_db'
            AUTH_DB_USERNAME = 'auth_user'
            AUTH_DB_PASSWORD = 'auth_secure_pass_2026'
            REDIS_HOST = 'localhost'
            REDIS_PORT = '6379'
            REDIS_PASSWORD = 'redis_secure_pass_2026'
            RABBITMQ_HOST = 'localhost'
            RABBITMQ_PORT = '5672'
            RABBITMQ_VHOST = '/'
            RABBITMQ_USERNAME = 'lms_rabbit_admin'
            RABBITMQ_PASSWORD = 'lms_rabbit_secure_pass_2026'
            JWT_SECRET_KEY = $jwtSecret
        }
        RunCommand = $mvnRunCmd
    },
    @{
        Key = 'course-service'
        Title = 'Course :8082'
        WorkingDir = "$root\course-service"
        Port = 8082
        IsJava = $true
        EnvVars = @{
            DB_HOST = 'localhost'
            DB_PORT = '5433'
            DB_NAME = 'course_db'
            DB_USER = 'course_user'
            DB_PASSWORD = 'course_secure_pass_2026'
            REDIS_HOST = 'localhost'
            REDIS_PORT = '6379'
            REDIS_PASSWORD = 'redis_secure_pass_2026'
            RABBITMQ_HOST = 'localhost'
            RABBITMQ_PORT = '5672'
            RABBITMQ_USER = 'lms_rabbit_admin'
            RABBITMQ_PASSWORD = 'lms_rabbit_secure_pass_2026'
            MINIO_ENDPOINT = 'http://localhost:9000'
            MINIO_ACCESS_KEY = 'lms_minio_admin'
            MINIO_SECRET_KEY = 'lms_minio_secure_pass_2026'
            AUTH_SERVICE_URL = 'http://localhost:8081'
            ASSESSMENT_SERVICE_URL = 'http://localhost:8084'
        }
        RunCommand = $mvnRunCmd
    },
    @{
        Key = 'enrollment-service'
        Title = 'Enrollment :8083'
        WorkingDir = "$root\enrollment-service"
        Port = 8083
        IsJava = $true
        EnvVars = @{
            DB_HOST = 'localhost'
            DB_PORT = '5435'
            DB_USER = 'enroll_user'
            DB_PASSWORD = 'enroll_secure_pass_2026'
            REDIS_HOST = 'localhost'
            REDIS_PORT = '6379'
            REDIS_PASSWORD = 'redis_secure_pass_2026'
            SPRING_DATA_REDIS_PASSWORD = 'redis_secure_pass_2026'
            RABBITMQ_HOST = 'localhost'
            RABBITMQ_PORT = '5672'
            RABBITMQ_USER = 'lms_rabbit_admin'
            RABBITMQ_PASSWORD = 'lms_rabbit_secure_pass_2026'
            JWT_SECRET_KEY = $jwtSecret
            COURSE_SERVICE_URL = 'http://localhost:8082'
            MINIO_ENDPOINT = 'http://localhost:9000'
            MINIO_ACCESS_KEY = 'lms_minio_admin'
            MINIO_SECRET_KEY = 'lms_minio_secure_pass_2026'
        }
        RunCommand = $mvnRunCmd
    },
    @{
        Key = 'assessment-service'
        Title = 'Assessment :8084'
        WorkingDir = "$root\assessment-service"
        Port = 8084
        IsJava = $true
        EnvVars = @{
            DB_HOST = 'localhost'
            DB_PORT = '5436'
            DB_USER = 'assess_user'
            DB_PASSWORD = 'assess_secure_pass_2026'
            REDIS_HOST = 'localhost'
            REDIS_PORT = '6379'
            REDIS_PASSWORD = 'redis_secure_pass_2026'
            SPRING_DATA_REDIS_PASSWORD = 'redis_secure_pass_2026'
            RABBITMQ_HOST = 'localhost'
            RABBITMQ_PORT = '5672'
            RABBITMQ_USER = 'lms_rabbit_admin'
            RABBITMQ_PASSWORD = 'lms_rabbit_secure_pass_2026'
            JWT_SECRET_KEY = $jwtSecret
            ENROLLMENT_SERVICE_URL = 'http://localhost:8083'
        }
        RunCommand = $mvnRunCmd
    },
    @{
        Key = 'community-service'
        Title = 'Community :8085'
        WorkingDir = "$root\community-service"
        Port = 8085
        IsJava = $true
        EnvVars = @{
            SERVER_PORT = '8085'
            DB_HOST = 'localhost'
            DB_PORT = '5434'
            DB_NAME = 'community_db'
            DB_USER = 'comm_user'
            DB_PASSWORD = 'comm_secure_pass_2026'
            REDIS_HOST = 'localhost'
            REDIS_PORT = '6379'
            REDIS_PASSWORD = 'redis_secure_pass_2026'
            RABBITMQ_HOST = 'localhost'
            RABBITMQ_PORT = '5672'
            RABBITMQ_USER = 'lms_rabbit_admin'
            RABBITMQ_PASSWORD = 'lms_rabbit_secure_pass_2026'
            COURSE_SERVICE_URL = 'http://localhost:8082'
            ENROLLMENT_SERVICE_URL = 'http://localhost:8083'
        }
        RunCommand = $mvnRunCmd
    },
    @{
        Key = 'notification-service'
        Title = 'Notification :8086'
        WorkingDir = "$root\notification-service"
        Port = 8086
        IsJava = $true
        EnvVars = @{
            SERVER_PORT = '8086'
            SPRING_PROFILES_ACTIVE = 'dev'
            NOTIF_DB_HOST = 'localhost'
            NOTIF_DB_PORT = '5437'
            NOTIF_DB_NAME = 'notification_db'
            NOTIF_DB_USERNAME = 'notif_user'
            NOTIF_DB_PASSWORD = 'notif_secure_pass_2026'
            REDIS_HOST = 'localhost'
            REDIS_PORT = '6379'
            REDIS_PASSWORD = 'redis_secure_pass_2026'
            RABBITMQ_HOST = 'localhost'
            RABBITMQ_PORT = '5672'
            RABBITMQ_VHOST = '/'
            RABBITMQ_USERNAME = 'lms_rabbit_admin'
            RABBITMQ_PASSWORD = 'lms_rabbit_secure_pass_2026'
            MAIL_HOST = '127.0.0.1'
            MAIL_PORT = '1025'
            MAIL_SMTP_AUTH = 'false'
            MAIL_SMTP_STARTTLS = 'false'
        }
        RunCommand = $mvnRunCmd
    },
    @{
        Key = 'lms-api-gateway'
        Title = 'Gateway :8080'
        WorkingDir = "$root\lms-api-gateway"
        Port = 8080
        IsJava = $true
        EnvVars = @{
            SPRING_PROFILES_ACTIVE = 'local'
            AUTH_SERVICE_URL = 'http://localhost:8081'
            COURSE_SERVICE_URL = 'http://localhost:8082'
            ENROLLMENT_SERVICE_URL = 'http://localhost:8083'
            ASSESSMENT_SERVICE_URL = 'http://localhost:8084'
            COMMUNITY_SERVICE_URL = 'http://localhost:8085'
            NOTIFICATION_SERVICE_URL = 'http://localhost:8086'
            RECOMMENDATION_SERVICE_URL = 'http://localhost:8087'
        }
        RunCommand = $mvnRunCmd
    },
    @{
        Key = 'recommendation-service'
        Title = 'Recommend AI :8087'
        WorkingDir = if ($aiDir) { $aiDir } else { "$root\recommendation-service" }
        Port = 8087
        IsJava = $false
        EnvVars = @{
            RECOMMENDATION_HOST = '0.0.0.0'
            RECOMMENDATION_PORT = '8087'
            DB_SYNC_ENABLED = 'true'
            COURSE_DB_HOST = 'localhost'
            COURSE_DB_PORT = '5433'
            COURSE_DB_NAME = 'course_db'
            COURSE_DB_USER = 'course_user'
            COURSE_DB_PASSWORD = 'course_secure_pass_2026'
            COMMUNITY_DB_HOST = 'localhost'
            COMMUNITY_DB_PORT = '5434'
            COMMUNITY_DB_NAME = 'community_db'
            COMMUNITY_DB_USER = 'comm_user'
            COMMUNITY_DB_PASSWORD = 'comm_secure_pass_2026'
            ENROLLMENT_DB_HOST = 'localhost'
            ENROLLMENT_DB_PORT = '5435'
            ENROLLMENT_DB_NAME = 'enrollment_db'
            ENROLLMENT_DB_USER = 'enroll_user'
            ENROLLMENT_DB_PASSWORD = 'enroll_secure_pass_2026'
            AUTH_DB_HOST = 'localhost'
            AUTH_DB_PORT = '5432'
            AUTH_DB_NAME = 'auth_db'
            AUTH_DB_USER = 'auth_user'
            AUTH_DB_PASSWORD = 'auth_secure_pass_2026'
            RECOMMENDATION_DB_HOST = 'localhost'
            RECOMMENDATION_DB_PORT = '5438'
            RECOMMENDATION_DB_NAME = 'recommendation_db'
            RECOMMENDATION_DB_USER = 'rec_user'
            RECOMMENDATION_DB_PASSWORD = 'rec_secure_pass_2026'
            REDIS_URL = 'redis://:redis_secure_pass_2026@localhost:6379/0'
            RABBITMQ_ENABLED = 'true'
            RABBITMQ_URL = 'amqp://lms_rabbit_admin:lms_rabbit_secure_pass_2026@localhost:5672/%2F'
            MINIO_PUBLIC_URL = 'http://localhost:9000'
            PYTHONUNBUFFERED = '1'
        }
        RunCommand = '$pyExe = $null; $pyArgs = @(); if (Test-Path .venv\Scripts\python.exe) { $pyExe = ".\.venv\Scripts\python.exe" } elseif ((Get-Command python -ErrorAction SilentlyContinue) -and ((Get-Command python).Source -notlike "*\WindowsApps\python.exe")) { $pyExe = "python" } elseif (Get-Command py -ErrorAction SilentlyContinue) { $pyExe = "py"; $pyArgs = @("-3") } else { Write-Error "Khong tim thay Python 3."; exit 1 }; & $pyExe @pyArgs -c "import fastapi, uvicorn, sklearn, psycopg2, pika" 2>$null; if ($LASTEXITCODE -ne 0) { Write-Host "Dang cai dat dependencies cho AI service..." -ForegroundColor Yellow; & $pyExe @pyArgs -m pip install -r requirements.txt }; & $pyExe @pyArgs -m uvicorn app.main:app --host 0.0.0.0 --port 8087'
    },
    @{
        Key = 'brainzone-web'
        Title = 'Web :5173'
        WorkingDir = "$root\brainzone-web"
        Port = 5173
        IsJava = $false
        EnvVars = @{
            VITE_API_GATEWAY_URL = 'http://localhost:8080'
            VITE_RECOMMENDATION_SERVICE_URL = 'http://localhost:8087'
        }
        RunCommand = 'if (-not (Test-Path node_modules)) { npm install }; npm run dev'
    }
)

if ($LowRam) {
    foreach ($s in $allSpecs) {
        if ($s.IsJava) {
            $s.EnvVars['MAVEN_OPTS'] = '-Xms64m -Xmx192m'
        }
    }
}

$serviceSpecs = @($allSpecs | Where-Object { $selectedKeys -contains $_.Key })

Write-Host "`n[3/4] Loc cac service chua chay..." -ForegroundColor Yellow
$toLaunch = @()
foreach ($svc in $serviceSpecs) {
    if (-not (Test-Path $svc.WorkingDir)) {
        Write-Warning "[SKIP] Khong tim thay thu muc: $($svc.WorkingDir)"
        continue
    }
    if (Test-PortListening -Port $svc.Port) {
        Write-Host "[SKIP] $($svc.Title) da dang chay tren cong $($svc.Port)." -ForegroundColor DarkYellow
        continue
    }
    $toLaunch += $svc
}

Write-Host "`n[4/4] Phat lenh khoi dong ($($toLaunch.Count) service)..." -ForegroundColor Yellow
$staggerMs = if ($LowRam) { 3000 } else { 150 }

if ($toLaunch.Count -eq 0) {
    Write-Host "[OK] Tat ca cac service trong nhom da dang chay san." -ForegroundColor Green
} elseif ($Background) {
    $logDir = "$root\logs"
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
    foreach ($svc in $toLaunch) {
        $encoded = Build-ServiceEncodedCommand -Title $svc.Title -EnvVars $svc.EnvVars -RunCommand $svc.RunCommand
        $outLog = "$logDir\$($svc.Key).out.log"
        $errLog = "$logDir\$($svc.Key).err.log"
        Start-Process powershell.exe -WorkingDirectory $svc.WorkingDir -WindowStyle Hidden `
            -RedirectStandardOutput $outLog -RedirectStandardError $errLog `
            -ArgumentList '-NoProfile', '-EncodedCommand', $encoded | Out-Null
        Write-Host "[BG]   $($svc.Title) -> logs\$($svc.Key).out.log" -ForegroundColor Green
        if ($svc.IsJava -and $LowRam) { Start-Sleep -Milliseconds $staggerMs }
    }
} else {
    $wtCmd = Get-Command wt.exe -ErrorAction SilentlyContinue
    if (-not $SeparateWindows -and $wtCmd) {
        $isFirstTab = $true
        foreach ($svc in $toLaunch) {
            $encoded = Build-ServiceEncodedCommand -Title $svc.Title -EnvVars $svc.EnvVars -RunCommand $svc.RunCommand
            $dir = $svc.WorkingDir.TrimEnd('\')
            $wtArg = "-w lms-dev new-tab --title `"$($svc.Title)`" -d `"$dir`" powershell.exe -NoExit -NoProfile -EncodedCommand $encoded"
            Start-Process -FilePath $wtCmd.Source -ArgumentList $wtArg | Out-Null
            Write-Host "[TAB]  $($svc.Title)" -ForegroundColor Green
            if ($isFirstTab) {
                Start-Sleep -Milliseconds ([math]::Max(900, $staggerMs))
                $isFirstTab = $false
            } else {
                Start-Sleep -Milliseconds $(if ($svc.IsJava) { $staggerMs } else { 200 })
            }
        }
    } else {
        if (-not $SeparateWindows -and -not $wtCmd) {
            Write-Warning "Khong tim thay Windows Terminal (wt.exe), chuyen sang mo cua so rieng."
        }
        foreach ($svc in $toLaunch) {
            $encoded = Build-ServiceEncodedCommand -Title $svc.Title -EnvVars $svc.EnvVars -RunCommand $svc.RunCommand
            Start-Process powershell.exe -WorkingDirectory $svc.WorkingDir -ArgumentList '-NoExit', '-NoProfile', '-EncodedCommand', $encoded | Out-Null
            Write-Host "[WIN]  $($svc.Title)" -ForegroundColor Green
            if ($svc.IsJava -and $LowRam) { Start-Sleep -Milliseconds $staggerMs }
        }
    }
}

Write-Host "`n======================================================================" -ForegroundColor Cyan
Write-Host "DA PHAT LENH KHOI DONG HE THONG! (Profile: $(if ($customOnlyUsed) { 'custom' } else { $Profile }))" -ForegroundColor Cyan
if ($selectedKeys -contains 'brainzone-web')          { Write-Host "  - Web Frontend:       http://localhost:5173" }
if ($selectedKeys -contains 'lms-api-gateway')        { Write-Host "  - API Gateway:        http://localhost:8080" }
if ($selectedKeys -contains 'auth-service')           { Write-Host "  - Auth Service:       http://localhost:8081  (DB localhost:5432)" }
if ($selectedKeys -contains 'course-service')         { Write-Host "  - Course Service:     http://localhost:8082  (DB localhost:5433)" }
if ($selectedKeys -contains 'enrollment-service')     { Write-Host "  - Enrollment Service: http://localhost:8083  (DB localhost:5435)" }
if ($selectedKeys -contains 'assessment-service')     { Write-Host "  - Assessment Service: http://localhost:8084  (DB localhost:5436)" }
if ($selectedKeys -contains 'community-service')      { Write-Host "  - Community Service:  http://localhost:8085  (DB localhost:5434)" }
if ($selectedKeys -contains 'notification-service')   { Write-Host "  - Notification Svc:   http://localhost:8086  (DB localhost:5437)" }
if ($selectedKeys -contains 'recommendation-service') { Write-Host "  - Recommend AI Svc:   http://localhost:8087  (Folder: $aiFolderName)" }
if ($needMailpit)                                     { Write-Host "  - Mailpit UI (OTP):   http://localhost:8025  (SMTP :1025)" }
if ($needDocker) {
    Write-Host "  - RabbitMQ UI:        http://localhost:15672"
    Write-Host "  - MinIO Console:      http://localhost:9001"
}
Write-Host "  - Kiem tra health:    Invoke-RestMethod http://localhost:8080/actuator/health"
Write-Host "  - Tat tat ca:         .\stop-services.ps1"
Write-Host "======================================================================" -ForegroundColor Cyan
