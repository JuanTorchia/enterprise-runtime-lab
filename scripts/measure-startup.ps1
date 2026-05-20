param(
  [string]$HealthUrl = "http://localhost:8080/ready",
  [int]$TimeoutSeconds = 60
)

$ErrorActionPreference = "Stop"
$start = Get-Date
$deadline = $start.AddSeconds($TimeoutSeconds)
$lastObserved = "no response observed"

while ((Get-Date) -lt $deadline) {
  try {
    $response = Invoke-WebRequest -UseBasicParsing -Uri $HealthUrl -TimeoutSec 2
    if ($response.StatusCode -eq 200) {
      $elapsed = ((Get-Date) - $start).TotalMilliseconds
      [pscustomobject]@{
        healthUrl = $HealthUrl
        readyAfterMs = [math]::Round($elapsed, 0)
      } | ConvertTo-Json
      exit 0
    }
    $lastObserved = "HTTP status $($response.StatusCode)"
  } catch {
    $lastObserved = $_.Exception.Message
    if ($null -ne $_.Exception.Response -and $null -ne $_.Exception.Response.StatusCode) {
      $lastObserved = "HTTP status $([int]$_.Exception.Response.StatusCode)"
    }
  } finally {
    Start-Sleep -Milliseconds 250
  }
}

throw "Service at $HealthUrl did not become ready within $TimeoutSeconds seconds. Last observed: $lastObserved"
