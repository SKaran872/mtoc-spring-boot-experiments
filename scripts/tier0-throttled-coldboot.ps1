# Tier 0 - Throttled (0.5 vCPU) Cold-Start Latency - 15 runs
# Measures: docker run issued -> first HTTP 200 on /actuator/health/readiness
# Matches normal-run config: network=docker_default, env vars DB_URL/DB_USER/DB_PASSWORD

$Trials = 15
$Image = "mtoc/product-service:tier0"
$ContainerName = "tier0-throttled-test"
$HostPort = 8081
$OutCsv = "results-tier0-throttled-coldboot.csv"
$Network = "docker_default"

if (-not (Test-Path $OutCsv)) {
    "trial,tier,cpu_limit,ttfr_ms,timestamp_utc" | Out-File -FilePath $OutCsv -Encoding utf8
}

for ($i = 1; $i -le $Trials; $i++) {
    Write-Host "[tier0-throttled] Trial $i/$Trials..."

    # Clean up any leftover container from a previous run
    docker rm -f $ContainerName 2>$null | Out-Null

    # Start timing right before issuing the run command
    $start = Get-Date

    docker run -d --name $ContainerName `
        --network $Network `
        --cpus="0.5" `
        -e DB_URL="jdbc:postgresql://mtoc-postgres:5432/mtoc" `
        -e DB_USER="mtoc" `
        -e DB_PASSWORD="mtoc" `
        -p "${HostPort}:8080" `
        $Image | Out-Null

    $ttfrMs = $null
    $maxAttempts = 600   # up to 60s at 100ms polling
    for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
        try {
            $resp = Invoke-WebRequest -Uri "http://localhost:$HostPort/actuator/health/readiness" -UseBasicParsing -TimeoutSec 1 -ErrorAction Stop
            if ($resp.StatusCode -eq 200) {
                $end = Get-Date
                $ttfrMs = [math]::Round(($end - $start).TotalMilliseconds)
                break
            }
        } catch {
            # not ready yet, ignore and retry
        }
        Start-Sleep -Milliseconds 100
    }

    if ($null -eq $ttfrMs) {
        Write-Host "  ! Timed out waiting for readiness"
        $ttfrMs = "TIMEOUT"
    } else {
        Write-Host "  TTFR: $ttfrMs ms"
    }

    $timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    "$i,tier0,0.5,$ttfrMs,$timestamp" | Out-File -FilePath $OutCsv -Encoding utf8 -Append

    docker rm -f $ContainerName 2>$null | Out-Null

    # brief pause between trials so the previous container's resources are fully released
    Start-Sleep -Seconds 2
}

Write-Host "Done. Results written to $OutCsv"