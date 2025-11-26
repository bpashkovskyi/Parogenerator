param(
    [string]$SourcePath = ".\source.txt"
)

Write-Host "=== Reading source file: $SourcePath ===" -ForegroundColor Cyan

if (-not (Test-Path $SourcePath)) {
    Write-Host "[ERROR] source.txt not found!" -ForegroundColor Red
    exit 1
}

# ============================================
# 1) LOAD CONFIG (SESID, GUID, TEACHER, PRT)
# ============================================

$lines   = Get-Content $SourcePath
$config  = @{ SESID=$null; GUID=$null; TEACHER=$null; PRT=$null }

foreach ($line in $lines) {
    $trim = $line.Trim()
    if ($trim -match '^(\w+)\s*=\s*([^#]+)') {
        $key = $matches[1].Trim()
        $val = $matches[2].Trim()

        if ($config.ContainsKey($key)) {
            $config[$key] = $val
        }
    }
}

Write-Host "=== CONFIG ===" -ForegroundColor Yellow
$config.GetEnumerator() | ForEach-Object { Write-Host "$($_.Key) = $($_.Value)" }
Write-Host ""

# Перевірка мінімального набору
if (!$config.SESID -or !$config.GUID -or !$config.TEACHER -or !$config.PRT) {
    Write-Host "[ERROR] Missing config values in source.txt" -ForegroundColor Red
    exit 1
}

# ============================================
# 2) PREPARE SESSION (ONLY SessGUID COOKIE)
# ============================================

$session = New-Object Microsoft.PowerShell.Commands.WebRequestSession
$session.UserAgent = "Mozilla/5.0"

$session.Cookies.Add(
    (New-Object System.Net.Cookie(
        "SessGUID",
        $config.GUID,
        "/",
        "dekanat.nung.edu.ua"
    ))
)

# ============================================
# 3) PROCESS SECTIONS AND SEND REQUEST PER DATE
# ============================================

$currentSection = $null
$tzn = $null

Write-Host "=== STARTING REQUEST LOOP ===" -ForegroundColor Cyan

foreach ($line in $lines) {

    $trim = $line.Trim()
    if (-not $trim) { continue }

    # ---- SECTION DETECT ----
    switch -Regex ($trim.ToUpper()) {
        '^\[LECTURE\]' {
            $currentSection = 'LECTURE'
            $tzn = 1
            Write-Host "`n-- Lecture section (tzn=1)" -ForegroundColor Green
            continue
        }
        '^\[PRACTICAL\]' {
            $currentSection = 'PRACTICAL'
            $tzn = 2
            Write-Host "`n-- Practical section (tzn=2)" -ForegroundColor Green
            continue
        }
        '^\[LABORATORY\]' {
            $currentSection = 'LABORATORY'
            $tzn = 3
            Write-Host "`n-- Laboratory section (tzn=3)" -ForegroundColor Green
            continue
        }
    }

	# Пропускаємо конфіг рядки
	if ($trim -match '^(SESID|GUID|TEACHER|PRT)\s*=') { continue }
	if (-not $currentSection) { continue }

	# Додатковий запобіжник: будь-який рядок, що починається з [, НЕ може бути датою
	if ($trim -match '^\[') {
		Write-Host "Skipping section-like line in date block: $trim" -ForegroundColor DarkGray
		continue
	}

	# ---- DATE LINE ----
	$datez = $trim
	Write-Host "Processing date: $datez  (section: $currentSection, tzn=$tzn)" -ForegroundColor Yellow

    # Build URL & BODY exactly as working example
    $url  = "https://dekanat.nung.edu.ua/cgi-bin/teachers.cgi?sesID=$($config.SESID)&n=10"
    $body = "hlf=0&prt=$($config.PRT)&prti=0&teacher=$($config.TEACHER)&action=insert&n=10&sesID=$($config.SESID)&m=-1&date_z=$datez&tzn=$tzn&result=&grade=2&remr="

    Write-Host "URL : $url"
    Write-Host "BODY: $body"

    try {
        $response = Invoke-WebRequest `
            -Uri $url `
            -Method POST `
            -WebSession $session `
            -ContentType "application/x-www-form-urlencoded" `
            -Body $body `
            -TimeoutSec 30

        Write-Host "[OK] StatusCode: $($response.StatusCode)" -ForegroundColor Green
        # Якщо хочеш вивід HTML — розкоментуй:
        # Write-Host $response.Content

    } catch {
        Write-Host "[ERROR] $_" -ForegroundColor Red
    }
}

Write-Host "`n=== DONE ===" -ForegroundColor Cyan
