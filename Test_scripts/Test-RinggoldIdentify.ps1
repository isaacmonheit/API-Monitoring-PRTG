# ============================================================
# LOCAL TEST SCRIPT - Ringgold Identify collection
# Not for PRTG deployment - run locally to validate first
#
# Validates:
#   1. Ringgold env JSON is readable and has required keys
#   2. Organization lookup endpoint responds and passes assertions
#
# Note: This collection uses API key auth, NOT the token-based
# auth used by the other collections. It also uses its own
# separate env file (ringgold identify.json), not the PRD env.
# ============================================================

# --- Point this at your local copy of the Ringgold env JSON ---
$EnvFile = "c:\Users\imonheit\Postman_env\Ringgold_Identify.json"

# ============================================================
Write-Host ""
Write-Host "=======================================" -ForegroundColor Cyan
Write-Host "  Ringgold Identify - Local Test       " -ForegroundColor Cyan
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

$requiredKeys = @("baseUrl", "api_key")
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
# The baseUrl value may itself contain {{host}} which Postman
# resolves automatically — we need to do that substitution manually
$baseUrl = $env["baseUrl"]
if ($env.ContainsKey("host") -and $env["host"]) {
    $baseUrl = $baseUrl -replace "\{\{host\}\}", $env["host"]
}
Write-Host ""
Write-Host "[5] Base URL will be: $baseUrl" -ForegroundColor Yellow

# -------------------------------------------------------
# STEP 6 — Note: no token auth for this collection
# -------------------------------------------------------
Write-Host ""
Write-Host "[6] Auth method: API key in Authorization header (no token call needed)" -ForegroundColor Yellow
Write-Host "    Header will be: Authorization: APIKEY ****" -ForegroundColor Gray

$ringgoldHeaders = @{
    Authorization = "APIKEY $($env['api_key'])"
    Accept        = "application/json"
}

# -------------------------------------------------------
# STEP 7 — Run the organization lookup check
# -------------------------------------------------------
Write-Host ""
Write-Host "[7] Running Ringgold Identify checks..." -ForegroundColor Yellow
Write-Host ""

$total  = 0
$passed = 0
$failed = 0
$results = [System.Collections.Generic.List[hashtable]]::new()

$ringgoldUrl = "$baseUrl/organizations/2112"

Write-Host "    Testing: Retrieve organization by id" -ForegroundColor Gray
Write-Host "    URL:     $ringgoldUrl" -ForegroundColor DarkGray
Write-Host "    Method:  GET" -ForegroundColor DarkGray
Write-Host "    Assert:  Status 200 AND body contains '2112' AND body contains 'Cardiff University'" -ForegroundColor DarkGray
Write-Host ""

try {
    $response = Invoke-WebRequest `
        -Uri             $ringgoldUrl `
        -Method          GET `
        -Headers         $ringgoldHeaders `
        -TimeoutSec      30 `
        -UseBasicParsing

    $statusCode = $response.StatusCode
    $bodyText   = $response.Content

    Write-Host "    Status code: $statusCode" -ForegroundColor $(if ($statusCode -eq 200) { "Green" } else { "Red" })

    # Assertion 1 — body contains ringgold id
    $assert1      = "2112"
    $assert1Found = $bodyText -like "*$assert1*"
    if ($assert1Found) {
        Write-Host "    Body check 1: PASS - contains '$assert1'" -ForegroundColor Green
    }
    else {
        Write-Host "    Body check 1: FAIL - does NOT contain '$assert1'" -ForegroundColor Red
        Write-Host "    Response preview: $($bodyText.Substring(0, [Math]::Min(400, $bodyText.Length)))" -ForegroundColor DarkGray
    }

    # Assertion 2 — body contains org name
    $assert2      = "Cardiff University"
    $assert2Found = $bodyText -like "*$assert2*"
    if ($assert2Found) {
        Write-Host "    Body check 2: PASS - contains '$assert2'" -ForegroundColor Green
    }
    else {
        Write-Host "    Body check 2: FAIL - does NOT contain '$assert2'" -ForegroundColor Red
        Write-Host "    Response preview: $($bodyText.Substring(0, [Math]::Min(400, $bodyText.Length)))" -ForegroundColor DarkGray
    }

    if ($statusCode -eq 200 -and $assert1Found -and $assert2Found) {
        $results.Add(@{ Name = "Ringgold - retrieve organization by id"; Result = "PASS"; Note = "Status 200, both body assertions passed" })
    }
    else {
        $note = @()
        if ($statusCode -ne 200) { $note += "Status was $statusCode (expected 200)" }
        if (-not $assert1Found)  { $note += "Missing '$assert1'" }
        if (-not $assert2Found)  { $note += "Missing '$assert2'" }
        $results.Add(@{ Name = "Ringgold - retrieve organization by id"; Result = "FAIL"; Note = ($note -join "; ") })
    }
}
catch {
    Write-Host "    FAIL: Request threw an error" -ForegroundColor Red
    Write-Host "    Error: $_" -ForegroundColor DarkGray
    $results.Add(@{ Name = "Ringgold - retrieve organization by id"; Result = "FAIL"; Note = "Exception: $_" })
}

# -------------------------------------------------------
# STEP 8 — Summary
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