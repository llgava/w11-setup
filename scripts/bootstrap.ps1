function Test-IsStaThread {
  return [System.Threading.Thread]::CurrentThread.GetApartmentState() -eq 'STA'
}

function Test-DispatcherShutDown {
  Add-Type -AssemblyName WindowsBase
  $dispatcher = [System.Windows.Threading.Dispatcher]::FromThread([System.Threading.Thread]::CurrentThread)
  return $null -ne $dispatcher -and $dispatcher.HasShutdownStarted
}

# Returns the exit code of the new process when the setup was relaunched there,
# or $null when it can run in this session.
function Restart-InStaIfNeeded {
  param(
    [switch]$SkipStaRelaunch,
    [string]$CatalogPath,
    [switch]$ListOnly
  )

  if ($SkipStaRelaunch) {
    return $null
  }

  # A WPF window can't open again on a thread whose dispatcher was shut down,
  # for example by an older version of this setup run earlier in this session.
  if ((Test-IsStaThread) -and -not (Test-DispatcherShutDown)) {
    return $null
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
  return $process.ExitCode
}

function Read-Catalog {
  if (-not (Test-Path -LiteralPath $script:CatalogFile)) {
    throw "Catalog not found at $($script:CatalogFile)."
  }

  $raw = Get-Content -LiteralPath $script:CatalogFile -Raw -Encoding UTF8
  return $raw | ConvertFrom-Json
}
