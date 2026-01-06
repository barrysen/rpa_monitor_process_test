param(
  [string[]]$SapProcessNames = @("saplogon", "saplgpad"),
  [string[]]$RpaProcessNames = @("rap", "RPAClient", "RPAService"),
  [int]$CheckIntervalSec = 15,
  [int]$FreezeConfirmChecks = 4,
  [double]$CpuDeltaThresholdSec = 0.05,
  [string]$RestartRpaCommand = "C:\rpa\start_rpa.bat",
  [string]$LogFile = "C:\rpa\logs\sap_watchdog.log"
)

function Write-Log([string]$level, [string]$message) {
  $ts = Get-Date -Format o
  $line = "$ts [$level] $message"
  Write-Output $line
  try { Add-Content -Path $LogFile -Value $line -ErrorAction SilentlyContinue } catch {}
}

function Get-ProcessesByNames([string[]]$names) {
  $list = @()
  foreach ($n in $names) {
    try {
      $p = Get-Process -Name $n -ErrorAction SilentlyContinue
      if ($p) { $list += $p }
    } catch {}
  }
  return $list
}

function Test-ProcessResponding($proc) {
  try {
    $p = Get-Process -Id $proc.Id -ErrorAction SilentlyContinue
    if (-not $p) { return $false }
    if ($p.MainWindowHandle -eq 0) { return $true }
    return [bool]$p.Responding
  } catch { return $true }
}

function Measure-ProcessCpuDeltaSec($proc, [int]$intervalSec) {
  try {
    $p1 = Get-Process -Id $proc.Id -ErrorAction SilentlyContinue
    if (-not $p1) { return $null }
    $cpu1 = $p1.CPU
    Start-Sleep -Seconds $intervalSec
    $p2 = Get-Process -Id $proc.Id -ErrorAction SilentlyContinue
    if (-not $p2) { return $null }
    $cpu2 = $p2.CPU
    return ($cpu2 - $cpu1)
  } catch { return $null }
}

function Kill-Processes([string[]]$names) {
  foreach ($n in $names) {
    try {
      Stop-Process -Name $n -Force -ErrorAction SilentlyContinue
      Write-Log "INFO" "Killed process $n"
    } catch {
      Write-Log "WARN" "Failed to kill process $n: $($_.Exception.Message)"
    }
  }
}

function Restart-Rpa([string]$cmd) {
  if ([string]::IsNullOrWhiteSpace($cmd)) {
    Write-Log "WARN" "RestartRpaCommand is empty; skip restart"
    return
  }
  try {
    Start-Process -FilePath $cmd -WindowStyle Hidden
    Write-Log "INFO" "Started RPA using $cmd"
  } catch {
    Write-Log "ERROR" "Failed to start RPA: $($_.Exception.Message)"
  }
}

Write-Log "INFO" "SAP Watchdog started"
if (-not (Test-Path (Split-Path -Parent $LogFile))) {
  try { New-Item -ItemType Directory -Path (Split-Path -Parent $LogFile) -Force | Out-Null } catch {}
}

$freezeCount = 0
while ($true) {
  $sapProcs = Get-ProcessesByNames $SapProcessNames
  if (-not $sapProcs -or $sapProcs.Count -eq 0) {
    Write-Log "DEBUG" "SAP processes not found"
    Start-Sleep -Seconds $CheckIntervalSec
    continue
  }

  $anyNotResponding = $false
  foreach ($sp in $sapProcs) {
    $responding = Test-ProcessResponding $sp
    if (-not $responding) { $anyNotResponding = $true; break }
  }

  if ($anyNotResponding) {
    $freezeCount++
    Write-Log "WARN" "SAP not responding detected ($freezeCount/$FreezeConfirmChecks)"
    if ($freezeCount -ge $FreezeConfirmChecks) {
      Write-Log "WARN" "SAP freeze confirmed; performing recovery"
      Kill-Processes $RpaProcessNames
      Kill-Processes $SapProcessNames
      Restart-Rpa $RestartRpaCommand
      $freezeCount = 0
      Start-Sleep -Seconds ($CheckIntervalSec * 2)
    }
    Start-Sleep -Seconds $CheckIntervalSec
    continue
  }

  $lowCpuDetected = $false
  foreach ($sp in $sapProcs) {
    $deltaSec = Measure-ProcessCpuDeltaSec $sp $CheckIntervalSec
    if ($deltaSec -eq $null) { continue }
    if ($deltaSec -lt $CpuDeltaThresholdSec) { $lowCpuDetected = $true; break }
  }
  if ($lowCpuDetected) {
    $freezeCount++
    Write-Log "WARN" "SAP low CPU activity ($freezeCount/$FreezeConfirmChecks)"
    if ($freezeCount -ge $FreezeConfirmChecks) {
      Write-Log "WARN" "SAP likely frozen by low CPU; performing recovery"
      Kill-Processes $RpaProcessNames
      Kill-Processes $SapProcessNames
      Restart-Rpa $RestartRpaCommand
      $freezeCount = 0
      Start-Sleep -Seconds ($CheckIntervalSec * 2)
    }
    continue
  } else {
    if ($freezeCount -gt 0) {
      Write-Log "INFO" "SAP activity restored; reset freeze counter"
      $freezeCount = 0
    }
  }

  Start-Sleep -Seconds $CheckIntervalSec
}
