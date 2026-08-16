# memory-measurement.ps1
# Measures peak container memory (RSS via `docker stats`) during cold start,
# across all 4 MTOC tiers, N=15 trials each, unrestricted CPU condition.
# Run from project root (where docker-compose.yml / k8s folder live)

$Trials         = 15
$ContainerName  = "mem-test"
$Network        = "docker_default"
$HealthUrl      = "http://localhost:8080/actuator/health/readiness"
$ResultsFile    = "results-memory-normalcpu.csv"
$MaxWaitSeconds = 30    # safety cap for readiness polling
$PostReadySeconds = 2   # keep sampling memory a bit after readiness to catch late warmup spikes
$SampleIntervalMs = 150 # how often to poll `docker stats`

$Tiers = @(
    @{ Name = "tier0"; Image = "mtoc/product-service:tier0" },
    @{ Name = "tier1"; Image = "mtoc/product-service:tier1" },
    @{ Name = "tier2"; Image = "mtoc/product-service:tier2" },
    @{ Name = "tier3"; Image = "mtoc/product-service:tier3" }
)

if (-not (Test-Path $ResultsFile)) {
    "trial,tier,peak_mem_mib,mem_at_ready_mib,ttfr_ms,timestamp_utc" | Out-File -FilePath $ResultsFile -Encoding utf8
}

function Remove-OldContainer {
    try {
        docker rm -f $ContainerName 2>&1 | Out-Null
    } catch {
        # No existing container to remove - safe to ignore
    }
}

function Parse-MemUsageMiB {
    param([string]$RawMemUsage)
    # docker stats MemUsage format looks like: "123.4MiB / 512MiB" or "1.2GiB / 4GiB"
    if ($RawMemUsage -eq $null -or $RawMemUsage -eq "") { return $null }
    $firstPart = ($RawMemUsage -split '/')[0].Trim()
    if ($firstPart -match '([\d\.]+)\s*GiB') {
        return [double]$matches[1] * 1024
    } elseif ($firstPart -match '([\d\.]+)\s*MiB') {
        return [double]$matches[1]
    } elseif ($firstPart -match '([\d\.]+)\s*KiB') {
        return [double]$matches[1] / 1024
    } else {
        return $null
    }
}

foreach ($tier in $Tiers) {
    for ($i = 1; $i -le $Trials; $i++) {
        Write-Host "[memory] $($tier.Name) - Trial $i/$Trials..."

        Remove-OldContainer

        $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

        docker run -d `
            --name $ContainerName `
            --network $Network `
            -p 8080:8080 `
            -e DB_URL="jdbc:postgresql://postgres:5432/mtoc" `
            -e DB_USER="mtoc" `
            -e DB_PASSWORD="mtoc" `
            $tier.Image | Out-Null

        $peakMemMiB = 0
        $memAtReadyMiB = $null
        $ready = $false
        $ttfrMs = $null
        $extraSamplingStart = $null

        while ($true) {
            $elapsed = $stopwatch.Elapsed.TotalSeconds

            # Stop the loop once we've been sampling long enough past readiness, or hit the hard timeout
            if ($ready -and $extraSamplingStart -ne $null) {
                if (((Get-Date) - $extraSamplingStart).TotalSeconds -ge $PostReadySeconds) { break }
            }
            if (-not $ready -and $elapsed -ge $MaxWaitSeconds) {
                Write-Host "  WARNING: readiness not reached within $MaxWaitSeconds s" -ForegroundColor Yellow
                break
            }

            # Sample memory
            try {
                $statsRaw = docker stats $ContainerName --no-stream --format "{{.MemUsage}}" 2>$null
                $memMiB = Parse-MemUsageMiB -RawMemUsage $statsRaw
                if ($memMiB -ne $null -and $memMiB -gt $peakMemMiB) {
                    $peakMemMiB = $memMiB
                }
            } catch {
                # container may not be up yet - ignore and retry next tick
            }

            # Check readiness (only until first success)
            if (-not $ready) {
                try {
                    $resp = Invoke-WebRequest -Uri $HealthUrl -UseBasicParsing -TimeoutSec 1 -ErrorAction Stop
                    if ($resp.StatusCode -eq 200) {
                        $ready = $true
                        $ttfrMs = [math]::Round($stopwatch.Elapsed.TotalMilliseconds)
                        $memAtReadyMiB = $memMiB
                        $extraSamplingStart = Get-Date
                    }
                } catch {
                    # not ready yet
                }
            }

            Start-Sleep -Milliseconds $SampleIntervalMs
        }

        Write-Host "  TTFR: $ttfrMs ms | Mem@Ready: $memAtReadyMiB MiB | Peak: $peakMemMiB MiB"

        $timestampUtc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
        "$i,$($tier.Name),$peakMemMiB,$memAtReadyMiB,$ttfrMs,$timestampUtc" | Out-File -FilePath $ResultsFile -Append -Encoding utf8

        Remove-OldContainer
        Start-Sleep -Seconds 2
    }
}

Write-Host "Done. Results written to $ResultsFile"