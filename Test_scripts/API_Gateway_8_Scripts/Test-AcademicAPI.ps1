# ============================================================
# LOCAL TEST SCRIPT - Academic API - Get Locations
# Not for PRTG deployment - run locally to validate first
#
# Validates:
#   1. PRD environment JSON is readable and has required keys
#   2. Auth call succeeds and returns a token
#   3. Get Requestor validates lambda is up
#   4. Academic API Get Locations endpoint passes assertion
# ============================================================

# --- Point this at your local copy of the PRD env JSON ---
$EnvFile = "c:\Users\imonheit\Postman_env\PRD_environment.json"

# ============================================================
Write-Host ""
Write-Host "=======================================" -ForegroundColor Cyan
Write-Host "  Academic API - Get Locations Test    " -ForegroundColor Cyan
Write-Host "=======================================" -ForegroundColor Cyan
Write-Host ""

# -------------------------------------------------------
# STEP 1 — Check the file exists
# -------------------------------------------------------
Write-Host "[1] Checking environment file..." -ForegroundColor Yellow

if (-not (Test-Path $EnvFile)) {
    Write-Host "    ERROR: File not found at: $EnvFile" -ForegroundColor Red
    Write-Host "    Update the `$EnvFile path at the top of this script." -ForegroundColor Red
    exit 1
}
Write-Host "    OK: File found" -ForegroundColor Green

# -------------------------------------------------------
# STEP 2 — Parse the JSON
# -------------------------------------------------------
Write-Host ""
Write-Host "[2] Parsing JSON..." -ForegroundColor Yellow

try {
    $envJson = Get-Content $EnvFile -Raw | ConvertFrom-Json
}
catch {
    Write-Host "    ERROR: Could not parse JSON. Is the file valid JSON?" -ForegroundColor Red
    Write-Host "    $_" -ForegroundColor Red
    exit 1
}
Write-Host "    OK: JSON parsed successfully" -ForegroundColor Green

# -------------------------------------------------------
# STEP 3 — Print ALL keys found in the file
# -------------------------------------------------------
Write-Host ""
Write-Host "[3] Keys found in environment file:" -ForegroundColor Yellow

$env = @{}
foreach ($item in $envJson.values) {
    $env[$item.key] = $item.value
    $preview = if ($item.value.Length -gt 6) { $item.value.Substring(0,6) + "..." } else { "***" }
    Write-Host "    - $($item.key) = $preview" -ForegroundColor Gray
}

# -------------------------------------------------------
# STEP 4 — Check for required keys
# -------------------------------------------------------
Write-Host ""
Write-Host "[4] Checking for required keys..." -ForegroundColor Yellow

$requiredKeys = @("api-svr", "client_id", "username", "password", "client_secret")
$allFound = $true

foreach ($key in $requiredKeys) {
    if ($env.ContainsKey($key) -and $env[$key]) {
        Write-Host "    OK: '$key' found" -ForegroundColor Green
    }
    else {
        Write-Host "    MISSING: '$key' not found or empty" -ForegroundColor Red
        $allFound = $false
    }
}

if (-not $allFound) {
    Write-Host ""
    Write-Host "    One or more required keys are missing." -ForegroundColor Red
    exit 1
}

# -------------------------------------------------------
# STEP 5 — Show base URL
# -------------------------------------------------------
$baseUrl = "https://$($env['api-svr'])"
Write-Host ""
Write-Host "[5] Base URL will be: $baseUrl" -ForegroundColor Yellow

# -------------------------------------------------------
# STEP 6 — Attempt auth
# -------------------------------------------------------
Write-Host ""
Write-Host "[6] Attempting auth call to $baseUrl/auth/accessToken ..." -ForegroundColor Yellow

$accessToken = $null

try {
    $tokenBody = @{
        grant_type    = "password"
        client_id     = $env["client_id"]
        username      = $env["username"]
        password      = $env["password"]
        client_secret = $env["client_secret"]
    }

    $tokenResponse = Invoke-RestMethod `
        -Uri         "$baseUrl/auth/accessToken" `
        -Method      POST `
        -Body        $tokenBody `
        -ContentType "application/x-www-form-urlencoded" `
        -TimeoutSec  30

    if ($tokenResponse.access_token) {
        $accessToken = $tokenResponse.access_token
        $preview = $accessToken.Substring(0, [Math]::Min(20, $accessToken.Length)) + "..."
        Write-Host "    OK: Token received -> $preview" -ForegroundColor Green
    }
    else {
        Write-Host "    ERROR: Auth call succeeded but no access_token in response" -ForegroundColor Red
        Write-Host ($tokenResponse | ConvertTo-Json -Depth 5) -ForegroundColor Gray
        exit 1
    }
}
catch {
    Write-Host "    ERROR: Auth request failed" -ForegroundColor Red
    Write-Host "    $_" -ForegroundColor Red
    exit 1
}

$authHeaders = @{
    Authorization = "Bearer $accessToken"
    Accept        = "application/json"
}

# -------------------------------------------------------
# STEP 7 — Get Requestor (lambda check)
# -------------------------------------------------------
Write-Host ""
Write-Host "[7] Checking Get Requestor (lambda validation)..." -ForegroundColor Yellow
Write-Host "    URL: $baseUrl/integration_v1.0/getRequestor" -ForegroundColor DarkGray

try {
    $requestorResp = Invoke-RestMethod `
        -Uri     "$baseUrl/integration_v1.0/getRequestor" `
        -Method  GET `
        -Headers $authHeaders `
        -TimeoutSec 30

    $requestorBody = $requestorResp | ConvertTo-Json -Depth 20
    if ($requestorBody -like "*cccEndUser*") {
        Write-Host "    OK: Get Requestor passed - contains 'cccEndUser'" -ForegroundColor Green
    }
    else {
        Write-Host "    ERROR: Get Requestor did not contain 'cccEndUser' - lambda may be down" -ForegroundColor Red
        exit 1
    }
}
catch {
    Write-Host "    ERROR: Get Requestor request failed" -ForegroundColor Red
    Write-Host "    $_" -ForegroundColor Red
    exit 1
}

# -------------------------------------------------------
# STEP 8 — Academic API - Get Locations
# -------------------------------------------------------
Write-Host ""
Write-Host "[8] Running Academic API - Get Locations check..." -ForegroundColor Yellow
Write-Host ""

$results = [System.Collections.Generic.List[hashtable]]::new()
$total   = 0
$passed  = 0
$failed  = 0

$url = "$baseUrl/academic_v1.0/users/locations"

Write-Host "    Testing: Academic API - Get Locations" -ForegroundColor Gray
Write-Host "    URL:     $url" -ForegroundColor DarkGray
Write-Host "    Method:  GET" -ForegroundColor DarkGray
Write-Host "    Assert:  Body contains 'iso_country_code'" -ForegroundColor DarkGray
Write-Host ""

try {
    $resp     = Invoke-RestMethod -Uri $url -Method GET -Headers $authHeaders -TimeoutSec 30
    $bodyText = $resp | ConvertTo-Json -Depth 20

    $assertString = "iso_country_code"
    $stringFound  = $bodyText -like "*$assertString*"

    if ($stringFound) {
        Write-Host "    Body check: PASS - contains '$assertString'" -ForegroundColor Green
        $results.Add(@{ Name = "Academic API - Get Locations"; Result = "PASS"; Note = "Body assertion passed" })
    }
    else {
        Write-Host "    Body check: FAIL - does NOT contain '$assertString'" -ForegroundColor Red
        Write-Host "    Response preview: $($bodyText.Substring(0, [Math]::Min(400, $bodyText.Length)))" -ForegroundColor DarkGray
        $results.Add(@{ Name = "Academic API - Get Locations"; Result = "FAIL"; Note = "Missing '$assertString'" })
    }
}
catch {
    Write-Host "    FAIL: Request threw an error" -ForegroundColor Red
    Write-Host "    Error: $_" -ForegroundColor DarkGray
    $results.Add(@{ Name = "Academic API - Get Locations"; Result = "FAIL"; Note = "Exception: $_" })
}

# -------------------------------------------------------
# STEP 9 — Summary
# -------------------------------------------------------
Write-Host ""
Write-Host "=======================================" -ForegroundColor Cyan
Write-Host "  SUMMARY" -ForegroundColor Cyan
Write-Host "=======================================" -ForegroundColor Cyan

foreach ($r in $results) {
    $total++
    if ($r.Result -eq "PASS") { $passed++ } else { $failed++ }
    $color = if ($r.Result -eq "PASS") { "Green" } else { "Red" }
    Write-Host "  [$($r.Result)] $($r.Name)" -ForegroundColor $color
    if ($r.Result -eq "FAIL") {
        Write-Host "         -> $($r.Note)" -ForegroundColor DarkGray
    }
}

Write-Host ""
Write-Host "  Passed: $passed / $total" -ForegroundColor $(if ($failed -eq 0) { "Green" } else { "Yellow" })

if ($failed -gt 0) {
    Write-Host "  Failed: $failed / $total" -ForegroundColor Red
    Write-Host ""
    Write-Host "  Fix the failures above before deploying to PRTG." -ForegroundColor Red
}
else {
    Write-Host ""
    Write-Host "  All checks passed. Safe to deploy to PRTG." -ForegroundColor Green
}

Write-Host ""
