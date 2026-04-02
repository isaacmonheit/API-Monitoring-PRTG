# ============================================================
# LOCAL TEST SCRIPT - Not for PRTG deployment
# Run this on your machine first to validate:
#   1. Your env JSON is readable and has the right keys
#   2. Auth call succeeds and returns a token
#   3. Each API endpoint responds and passes its assertion
# ============================================================

# --- Point this at your local copy of the PRD env JSON ---
$EnvFile = "c:\Users\imonheit\Postman_env\PRD_environment.json"

# ============================================================
Write-Host ""
Write-Host "=======================================" -ForegroundColor Cyan
Write-Host "  PRTG Sensor - Local Validation Test  " -ForegroundColor Cyan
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
# STEP 4 — Check for the specific keys the sensor needs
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
    Write-Host "    Check the key names above against what the sensor expects." -ForegroundColor Red
    Write-Host "    Common issues: 'api-svr' vs 'api_svr', 'clientId' vs 'client_id', etc." -ForegroundColor Red
    exit 1
}

# -------------------------------------------------------
# STEP 5 — Show the base URL we'll be hitting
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
# STEP 7 — Run each API check
# -------------------------------------------------------
Write-Host ""
Write-Host "[7] Running API checks..." -ForegroundColor Yellow
Write-Host ""

$authHeaders = @{
    Authorization = "Bearer $accessToken"
    Accept        = "application/json"
}

$results = @()

function Test-Endpoint {
    param(
        [string]$Name,
        [string]$Url,
        [string]$Method = "GET",
        [hashtable]$Headers,
        [string]$AssertContains,
        [string]$Body = $null,
        [string]$ContentType = "application/json"
    )

    Write-Host "    Testing: $Name" -ForegroundColor Gray
    Write-Host "    URL:     $Url" -ForegroundColor DarkGray

    try {
        $params = @{
            Uri        = $Url
            Method     = $Method
            Headers    = $Headers
            TimeoutSec = 30
        }
        if ($Body) {
            $params["Body"]        = $Body
            $params["ContentType"] = $ContentType
        }

        $resp     = Invoke-RestMethod @params
        $bodyText = $resp | ConvertTo-Json -Depth 20

        if ($bodyText -like "*$AssertContains*") {
            Write-Host "    PASS: Response contains '$AssertContains'" -ForegroundColor Green
            return @{ Name = $Name; Result = "PASS"; Note = "Contains '$AssertContains'" }
        }
        else {
            Write-Host "    FAIL: Response does NOT contain '$AssertContains'" -ForegroundColor Red
            Write-Host "    Response preview: $($bodyText.Substring(0, [Math]::Min(300, $bodyText.Length)))" -ForegroundColor DarkGray
            return @{ Name = $Name; Result = "FAIL"; Note = "Missing '$AssertContains'" }
        }
    }
    catch {
        Write-Host "    FAIL: Request threw an error" -ForegroundColor Red
        Write-Host "    Error: $_" -ForegroundColor DarkGray
        return @{ Name = $Name; Result = "FAIL"; Note = "Exception: $_" }
    }
    finally {
        Write-Host ""
    }
}

$results += Test-Endpoint -Name "Get Requestor (lambda check)" `
    -Url "$baseUrl/integration_v1.0/getRequestor" `
    -Headers $authHeaders `
    -AssertContains "cccEndUser"

$results += Test-Endpoint -Name "Academic API - Get Locations" `
    -Url "$baseUrl/academic_v1.0/users/locations" `
    -Headers $authHeaders `
    -AssertContains "iso_country_code"

$results += Test-Endpoint -Name "Gateway_v1.0 - Get Locations" `
    -Url "$baseUrl/gateway_v1.0/locations" `
    -Headers $authHeaders `
    -AssertContains "iso_country_code"

$gbsHeaders = $authHeaders.Clone()
$gbsHeaders["Content-Type"] = "application/json"
$gbsHeaders["ccc-org-id"]   = "c2660910-fe56-4096-a94c-6de120ec6029"
$results += Test-Endpoint -Name "Global Federated Search (GBS)" `
    -Url "$baseUrl/gbs_v1.0/query" `
    -Method POST `
    -Headers $gbsHeaders `
    -Body '{ "datasources": [ "PubMed" ], "query": "symptom", "userName": "monitor_websites@copyright.com" }' `
    -AssertContains "cacheId"

$results += Test-Endpoint -Name "Rights_v1.0 - by ISBN" `
    -Url "$baseUrl/rights_v1.0/publications/978-84-201-0301-3/permissions?location=US" `
    -Headers $authHeaders `
    -AssertContains "Moby Dick"

$results += Test-Endpoint -Name "Rights_v1.0 - by Title" `
    -Url "$baseUrl/rights_v1.0/publication/permissions/search?title=NATURE&location=VN&limit=2" `
    -Headers $authHeaders `
    -AssertContains "resolution"

$results += Test-Endpoint -Name "RLSC Get Journals" `
    -Url "$baseUrl/rlsc-manuscript_v2.0/publishers/ACS/journals.json" `
    -Headers $authHeaders `
    -AssertContains "journals"

$results += Test-Endpoint -Name "XFM - Get Users Orgs" `
    -Url "$baseUrl/xfm_v1.0/users/organizations" `
    -Headers $authHeaders `
    -AssertContains "ProGlobal"

$results += Test-Endpoint -Name "XFM - Get Corpora" `
    -Url "$baseUrl/xfm_v1.0/corpora" `
    -Headers $authHeaders `
    -AssertContains "MAIN"

# -------------------------------------------------------
# STEP 8 — Summary
# -------------------------------------------------------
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
