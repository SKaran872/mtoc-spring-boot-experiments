# tier3-throttled-coldboot.ps1
# Throttled (0.5 vCPU) cold-start measurement for Tier 3 (PGO-Optimized Native Image)
# Run from project root (where docker-compose.yml / k8s folder live)

$ImageName      = "mtoc/product-service:tier3"
$ContainerName  = "tier3-throttled-test"
$CpuLimit       = "0.5"
$Trials         = 15
$Network        = "docker_default"
$HealthUrl      = "http://localhost:8080/actuator/health/readiness"
$ResultsFile    = "results-tier3-throttled-coldboot.csv"
$MaxWaitSeconds = 60   # safety cap per trial so a hung container doesn't stall the whole run

# Create CSV with header if it doesn't exist yet
if (-not (Test-Path $ResultsFile)) {
    "trial,tier,cpu_limit,ttfr_ms,timestamp_utc" | Out-File -FilePath $ResultsFile -Encoding utf8
}

function Remove-OldContainer {
    try {
        docker rm -f $ContainerName 2>&1 | Out-Null
    } catch {
        # No existing container to remove - safe to ignore
    }
}

for ($i = 1; $i -le $Trials; $i++) {
    Write-Host "[tier3-throttled] Trial $i/$Trials..."

    Remove-OldContainer

    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

    docker run -d `
        --name $ContainerName `
        --network $Network `
        --cpus $CpuLimit `
        -p 8080:8080 `
        -e DB_URL="jdbc:postgresql://postgres:5432/mtoc" `
        -e DB_USER="mtoc" `
        -e DB_PASSWORD="mtoc" `
        $ImageName | Out-Null

    $ready = $false
    while ($stopwatch.Elapsed.TotalSeconds -lt $MaxWaitSeconds) {
        try {
            $resp = Invoke-WebRequest -Uri $HealthUrl -UseBasicParsing -TimeoutSec 2 -ErrorAction Stop
            if ($resp.StatusCode -eq 200) {
                $ready = $true
                break
            }
        } catch {
            Start-Sleep -Milliseconds 200
        }
    }

    $stopwatch.Stop()
    $ttfrMs = [math]::Round($stopwatch.Elapsed.TotalMilliseconds)

    if (-not $ready) {
        Write-Host "  WARNING: Trial $i did not reach readiness within $MaxWaitSeconds s - recording anyway, review this row." -ForegroundColor Yellow
    }

    Write-Host "  TTFR: $ttfrMs ms"

    $timestampUtc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    "$i,tier3,$CpuLimit,$ttfrMs,$timestampUtc" | Out-File -FilePath $ResultsFile -Append -Encoding utf8

    Remove-OldContainer
    Start-Sleep -Seconds 2
}

Write-Host "Done. Results written to $ResultsFile"