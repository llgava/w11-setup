function Start-PackageScan {
  param(
    [Parameter(Mandatory = $true)]$State,
    [Parameter(Mandatory = $true)]$Catalog
  )

  $packageIds = @()
  foreach ($group in $Catalog.groups) {
    foreach ($package in $group.packages) {
      $packageIds += [string]$package.id
    }
  }

  $scanWorker = [powershell]::Create()
  $scanWorker.AddScript({
      param($State, $PackageIds)

      try {
        $winget = Get-Command winget -ErrorAction SilentlyContinue
        $State.WingetAvailable = [bool]$winget

        if ($State.WingetAvailable) {
          $listText = & winget list --accept-source-agreements --disable-interactivity 2>&1 | Out-String
          foreach ($packageId in $PackageIds) {
            $State.InstalledMap[$packageId] = $listText -match [regex]::Escape($packageId)
          }
        }
      } finally {
        $State.ScanDone = $true
      }
    }) | Out-Null

  [void]$scanWorker.AddArgument($State)
  [void]$scanWorker.AddArgument($packageIds)

  $scanRunspace = [runspacefactory]::CreateRunspace()
  $scanRunspace.ApartmentState = 'MTA'
  $scanRunspace.Open()
  $scanWorker.Runspace = $scanRunspace
  $script:ScanWorker = $scanWorker
  $script:ScanRunspace = $scanRunspace
  [void]$scanWorker.BeginInvoke()
}

function Start-InstallWorker {
  param(
    [Parameter(Mandatory = $true)]$State,
    [Parameter(Mandatory = $true)]$Packages,
    [bool]$RunDebloat,
    [bool]$UpgradeInstalled
  )

  $worker = [powershell]::Create()
  $worker.AddScript({
      param($State, $Packages, $RunDebloat, $UpgradeInstalled, $DebloatUrl)

      function Add-WorkerLog {
        param([string]$Message)
        [void]$State.Logs.Add($Message)
      }

      function Invoke-WorkerWinget {
        param([string[]]$Arguments)
        $output = & winget @Arguments 2>&1 | Out-String
        return @{
          ExitCode = $LASTEXITCODE
          Output   = $output
        }
      }

      function Invoke-WorkerDebloat {
        param([string]$DebloatUrl)

        # The Win11Debloat launcher calls Clear-Host. That fails inside this
        # background runspace, so the launcher has to run in its own console.
        $launcherPath = Join-Path $env:TEMP 'w11-setup-win11debloat.ps1'
        $debloatScript = [string](Invoke-RestMethod -Uri $DebloatUrl)
        if ([string]::IsNullOrWhiteSpace($debloatScript)) {
          throw 'The Win11Debloat launcher download was empty.'
        }

        $utf8 = New-Object System.Text.UTF8Encoding $false
        [System.IO.File]::WriteAllText($launcherPath, $debloatScript, $utf8)

        $powershellPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $startInfo = New-Object System.Diagnostics.ProcessStartInfo
        $startInfo.FileName = $powershellPath
        $startInfo.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$launcherPath`" -RunDefaults -Silent"
        $startInfo.UseShellExecute = $false
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        $startInfo.CreateNoWindow = $true
        $startInfo.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden

        $process = [System.Diagnostics.Process]::Start($startInfo)
        if ($null -eq $process) {
          throw 'Could not start the Win11Debloat launcher.'
        }

        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()

        $output = (($stdoutTask.Result, $stderrTask.Result) -join [Environment]::NewLine).Trim()
        return @{
          ExitCode = $process.ExitCode
          Output   = $output
        }
      }

      try {
        $listText = ''
        if (Get-Command winget -ErrorAction SilentlyContinue) {
          $listText = & winget list --accept-source-agreements --disable-interactivity 2>&1 | Out-String
        }

        $totalSteps = $Packages.Count
        if ($RunDebloat) { $totalSteps += 1 }
        if ($totalSteps -lt 1) { $totalSteps = 1 }

        $completed = 0
        $failures = 0

        foreach ($package in $Packages) {
          $State.Title = "Installing $($package.Name)..."
          Add-WorkerLog "-> $($package.Name) [$($package.Id)]"

          $alreadyInstalled = $listText -match [regex]::Escape($package.Id)
          if ($alreadyInstalled -and -not $UpgradeInstalled) {
            Add-WorkerLog '   already installed, skipping.'
          } else {
            $verb = if ($alreadyInstalled) { 'upgrade' } else { 'install' }
            $result = Invoke-WorkerWinget -Arguments @(
              $verb,
              '--id', $package.Id,
              '--exact',
              '--source', 'winget',
              '--silent',
              '--accept-package-agreements',
              '--accept-source-agreements',
              '--disable-interactivity'
            )

            $okCodes = @(0, -1978335189, -1978335212)
            if ($okCodes -contains $result.ExitCode) {
              if ($alreadyInstalled) {
                Add-WorkerLog '   updated or already up to date.'
              } else {
                Add-WorkerLog '   installed.'
              }
            } else {
              $failures += 1
              Add-WorkerLog "   failed with code $($result.ExitCode)."
            }
          }

          $completed += 1
          $State.Progress = [math]::Round(($completed / $totalSteps) * 100, 0)
        }

        if ($RunDebloat) {
          $State.Title = 'Running Windows debloat...'
          Add-WorkerLog '-> Windows debloat'
          try {
            $debloatResult = Invoke-WorkerDebloat -DebloatUrl $DebloatUrl
            if ($debloatResult.ExitCode -eq 0) {
              Add-WorkerLog '   debloat finished.'
            } else {
              $failures += 1
              Add-WorkerLog "   debloat failed with code $($debloatResult.ExitCode)."
              if ($debloatResult.Output) {
                $detail = ($debloatResult.Output -split '\r?\n' | Where-Object { $_.Trim() } | Select-Object -Last 4) -join ' '
                if ($detail) {
                  Add-WorkerLog "   $detail"
                }
              }
            }
          } catch {
            $failures += 1
            Add-WorkerLog "   debloat failed: $($_.Exception.Message)"
          }
          $completed += 1
          $State.Progress = [math]::Round(($completed / $totalSteps) * 100, 0)
        }

        $State.Progress = 100
        if ($failures -gt 0) {
          $State.Title = "Finished with $failures failure(s)."
          $State.ErrorMessage = 'Some items failed. Review the log above.'
        } else {
          $State.Title = 'Installation complete.'
        }
      } catch {
        $State.Title = 'The installation was interrupted.'
        $State.ErrorMessage = $_.Exception.Message
        Add-WorkerLog "Error: $($_.Exception.Message)"
      } finally {
        $State.Done = $true
        $State.Running = $false
      }
    }) | Out-Null

  [void]$worker.AddArgument($State)
  [void]$worker.AddArgument($Packages)
  [void]$worker.AddArgument($RunDebloat)
  [void]$worker.AddArgument($UpgradeInstalled)
  [void]$worker.AddArgument($script:DebloatUrl)

  $runspace = [runspacefactory]::CreateRunspace()
  $runspace.ApartmentState = 'MTA'
  $runspace.Open()
  $worker.Runspace = $runspace
  $script:InstallWorker = $worker
  $script:InstallRunspace = $runspace
  $script:InstallHandle = $worker.BeginInvoke()
}
