function Test-IsStaThread {
  return [System.Threading.Thread]::CurrentThread.GetApartmentState() -eq 'STA'
}

function Restart-InStaIfNeeded {
  param(
    [switch]$SkipStaRelaunch,
    [string]$CatalogPath,
    [switch]$ListOnly
  )

  if ($SkipStaRelaunch -or (Test-IsStaThread)) {
    return
  }

  $entryScript = Join-Path $script:RuntimeRoot 'install.ps1'
  $relaunchArgs = @(
    '-STA'
    '-NoProfile'
    '-ExecutionPolicy', 'Bypass'
    '-File', $entryScript
    '-SkipStaRelaunch'
  )

  if ($CatalogPath) {
    $relaunchArgs += @('-CatalogPath', $CatalogPath)
  }

  if ($ListOnly) {
    $relaunchArgs += '-ListOnly'
  }

  $process = Start-Process -FilePath 'powershell.exe' -ArgumentList $relaunchArgs -Wait -PassThru
  exit $process.ExitCode
}

function Read-Catalog {
  if (-not (Test-Path -LiteralPath $script:CatalogFile)) {
    throw "Catalog not found at $($script:CatalogFile)."
  }

  $raw = Get-Content -LiteralPath $script:CatalogFile -Raw -Encoding UTF8
  return $raw | ConvertFrom-Json
}
