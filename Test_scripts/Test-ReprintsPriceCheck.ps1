# ============================================================
# THERE IS AN ERROR:
# The Reprints assertion string com.copyright.rup.reprints.domain.OrderEstimate is no longer in the response —
# the API now returns reprintsCost instead. Need to figure that out
#
#
# LOCAL TEST SCRIPT - Reprints Price Check collection
# Not for PRTG deployment - run locally to validate first
#
# Validates:
#   1. PRD environment JSON is readable and has required keys
#   2. Auth call succeeds and returns a token
#   3. Reprints get price endpoint responds and passes assertions
# ============================================================

# --- Point this at your local copy of the PRD env JSON ---
$EnvFile = "c:\Users\imonheit\Postman_env\PRD_environment.json"

# ============================================================
Write-Host ""
Write-Host "=======================================" -ForegroundColor Cyan
Write-Host "  Reprints Price Check - Local Test    " -ForegroundColor Cyan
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
    Write-Host "    Check the key names printed in step 3 against what the sensor expects." -ForegroundColor Red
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
        Write-Host "    Full response:" -ForegroundColor Red
        Write-Host ($tokenResponse | ConvertTo-Json -Depth 5) -ForegroundColor Gray
        exit 1
    }
}
catch {
    Write-Host "    ERROR: Auth request failed" -ForegroundColor Red
    Write-Host "    $_" -ForegroundColor Red
    exit 1
}

# -------------------------------------------------------
# STEP 7 — Reprints get price check
# -------------------------------------------------------
Write-Host ""
Write-Host "[7] Running Reprints Price Check..." -ForegroundColor Yellow
Write-Host ""

$results = @()

$reprintsBody = @"
{
    "@class": "com.copyright.rup.reprints.domain.request.EstimateOrderRequest",
    "color": "BW",
    "cover": "SELF",
    "pageCount": "12",
    "orderType": "PRINT",
    "printerId": "sheridan",
    "extPublisherId": "5dce37e8-d91e-4664-9862-1e679561b316",
    "quantity": "25",
    "shipToCity": "Danvers",
    "shipToCountry": "US",
    "shipToZip": "01923",
    "currency": "USD"
}
"@

$reprintsUrl = "$baseUrl/rprnt_v1.0/reprints/quote.json"

Write-Host "    Testing: Reprints - get price" -ForegroundColor Gray
Write-Host "    URL:     $reprintsUrl" -ForegroundColor DarkGray
Write-Host "    Method:  POST" -ForegroundColor DarkGray
Write-Host "    Assert:  Status 200 AND body contains 'com.copyright.rup.reprints.domain.OrderEstimate'" -ForegroundColor DarkGray
Write-Host ""

try {
    $reprintsHeaders = @{
        Authorization  = "Bearer $accessToken"
        Accept         = "application/json"
        "Content-Type" = "application/json"
    }

    # Use Invoke-WebRequest instead of Invoke-RestMethod so we can
    # inspect the status code explicitly (mirrors the Postman status 200 check)
    $reprintsResponse = Invoke-WebRequest `
        -Uri             $reprintsUrl `
        -Method          POST `
        -Headers         $reprintsHeaders `
        -Body            $reprintsBody `
        -ContentType     "application/json" `
        -TimeoutSec      30 `
        -UseBasicParsing

    $statusCode = $reprintsResponse.StatusCode
    $bodyText   = $reprintsResponse.Content

    Write-Host "    Status code: $statusCode" -ForegroundColor $(if ($statusCode -eq 200) { "Green" } else { "Red" })

    $assertString = "com.copyright.rup.reprints.domain.OrderEstimate"
    $stringFound  = $bodyText -like "*$assertString*"

    if ($stringFound) {
        Write-Host "    Body check: PASS - contains '$assertString'" -ForegroundColor Green
    }
    else {
        Write-Host "    Body check: FAIL - does NOT contain '$assertString'" -ForegroundColor Red
        Write-Host "    Response preview: $($bodyText.Substring(0, [Math]::Min(400, $bodyText.Length)))" -ForegroundColor DarkGray
    }

    if ($statusCode -eq 200 -and $stringFound) {
        $results += @{ Name = "Reprints - get price"; Result = "PASS"; Note = "Status 200, body assertion passed" }
    }
    else {
        $note = @()
        if ($statusCode -ne 200)  { $note += "Status was $statusCode (expected 200)" }
        if (-not $stringFound)    { $note += "Missing '$assertString'" }
        $results += @{ Name = "Reprints - get price"; Result = "FAIL"; Note = ($note -join "; ") }
    }
}
catch {
    Write-Host "    FAIL: Request threw an error" -ForegroundColor Red
    Write-Host "    Error: $_" -ForegroundColor DarkGray
    $results += @{ Name = "Reprints - get price"; Result = "FAIL"; Note = "Exception: $_" }
}

# -------------------------------------------------------
# STEP 8 — Summary
# -------------------------------------------------------
Write-Host ""
Write-Host "=======================================" -ForegroundColor Cyan
Write-Host "  SUMMARY" -ForegroundColor Cyan
Write-Host "=======================================" -ForegroundColor Cyan

$passed = ($results | Where-Object { $_.Result -eq "PASS" }).Count
$failed = ($results | Where-Object { $_.Result -eq "FAIL" }).Count

foreach ($r in $results) {
    $color = if ($r.Result -eq "PASS") { "Green" } else { "Red" }
    Write-Host "  [$($r.Result)] $($r.Name)" -ForegroundColor $color
    if ($r.Result -eq "FAIL") {
        Write-Host "         -> $($r.Note)" -ForegroundColor DarkGray
    }
}

Write-Host ""
Write-Host "  Passed: $passed / $($results.Count)" -ForegroundColor $(if ($failed -eq 0) { "Green" } else { "Yellow" })

if ($failed -gt 0) {
    Write-Host "  Failed: $failed / $($results.Count)" -ForegroundColor Red
    Write-Host ""
    Write-Host "  Fix the failures above before deploying to PRTG." -ForegroundColor Red
}
else {
    Write-Host ""
    Write-Host "  All checks passed. Safe to deploy to PRTG." -ForegroundColor Green
}

Write-Host ""
