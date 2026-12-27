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
    [bool]$UpgradeInstalled,
    [bool]$EnableDeveloperMode,
    [bool]$InstallCursor,
    $GitConfig,
    [string]$NewComputerName
  )

  $worker = [powershell]::Create()
  $worker.AddScript({
      param($State, $Packages, $RunDebloat, $UpgradeInstalled, $DebloatUrl, $EnableDeveloperMode, $InstallCursor, $CursorSource, $GitConfig, $NewComputerName)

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

      function Enable-WorkerDeveloperMode {
        param(
          [string]$KeyPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock',
          [string]$RegKeyPath = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
        )

        $valueName = 'AllowDevelopmentWithoutDevLicense'
        $readValue = {
          $item = Get-ItemProperty -LiteralPath $KeyPath -Name $valueName -ErrorAction SilentlyContinue
          if ($item) { [int]$item.$valueName } else { 0 }
        }

        if ((& $readValue) -eq 1) {
          Add-WorkerLog '   Developer Mode is already on.'
          return
        }

        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $isAdmin = ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if ($isAdmin) {
          if (-not (Test-Path -LiteralPath $KeyPath)) {
            New-Item -Path $KeyPath -Force | Out-Null
          }
          New-ItemProperty -LiteralPath $KeyPath -Name $valueName -PropertyType DWord -Value 1 -Force | Out-Null
        } else {
          # HKLM needs administrator rights: ask through UAC for this one change.
          Add-WorkerLog '   asking for administrator permission...'
          $process = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\reg.exe') `
            -ArgumentList @('add', "`"$RegKeyPath`"", '/v', $valueName, '/t', 'REG_DWORD', '/d', '1', '/f') `
            -Verb RunAs -WindowStyle Hidden -Wait -PassThru
          if ($process.ExitCode -ne 0) {
            throw "reg.exe failed with code $($process.ExitCode)."
          }
        }

        if ((& $readValue) -ne 1) {
          throw 'the setting did not stick.'
        }
        Add-WorkerLog '   Developer Mode is on.'
      }

      function Invoke-WorkerWsl {
        param([string[]]$Arguments)
        $previous = $env:WSL_UTF8
        $env:WSL_UTF8 = '1'
        try {
          $output = & (Join-Path $env:SystemRoot 'System32\wsl.exe') @Arguments 2>&1 | Out-String
          return @{
            ExitCode = $LASTEXITCODE
            Output   = $output
          }
        } finally {
          $env:WSL_UTF8 = $previous
        }
      }

      function Invoke-WorkerWslElevated {
        param([string[]]$Arguments)
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $isAdmin = ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if ($isAdmin) {
          return (Invoke-WorkerWsl -Arguments $Arguments).ExitCode
        }
        $process = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wsl.exe') -ArgumentList $Arguments `
          -Verb RunAs -WindowStyle Hidden -Wait -PassThru
        return $process.ExitCode
      }

      function Test-WorkerWslPlatform {
        $platform = Get-CimInstance -ClassName Win32_OptionalFeature -Filter "Name='VirtualMachinePlatform'" -ErrorAction SilentlyContinue
        if (-not $platform -or $platform.InstallState -ne 1) {
          return $false
        }
        return (Invoke-WorkerWsl -Arguments @('--version')).ExitCode -eq 0
      }

      function Install-WorkerWsl {
        param([string]$RunOnceKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce')

        $justInstalled = $false
        if (Test-WorkerWslPlatform) {
          Add-WorkerLog '   WSL2 is already installed.'
        } else {
          # The optional components need administrator rights: ask through UAC.
          Add-WorkerLog '   installing WSL2 (asks for administrator permission)...'
          $code = Invoke-WorkerWslElevated -Arguments @('--install', '--no-distribution')
          if (@(0, 3010) -notcontains $code) {
            throw "wsl --install failed with code $code."
          }
          $justInstalled = $true
          $State.RestartRequired = $true
          Add-WorkerLog '   WSL2 installed.'
        }

        $installed = Invoke-WorkerWsl -Arguments @('--list', '--quiet')
        if ($installed.ExitCode -eq 0) {
          $ubuntu = @($installed.Output -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^Ubuntu' })
          if ($ubuntu.Count -gt 0) {
            Add-WorkerLog "   $($ubuntu[0]) is already installed."
            return
          }
        }

        # Newest Ubuntu-YY.04 in the online list; plain "Ubuntu" also tracks the latest LTS.
        $distro = 'Ubuntu'
        $online = Invoke-WorkerWsl -Arguments @('--list', '--online')
        if ($online.ExitCode -eq 0) {
          $latest = $online.Output -split '\r?\n' | ForEach-Object {
            if ($_ -match '^\s*(Ubuntu-(\d+)\.04)\s') {
              [pscustomobject]@{ Name = $Matches[1]; Year = [int]$Matches[2] }
            }
          } | Sort-Object Year -Descending | Select-Object -First 1
          if ($latest) {
            $distro = $latest.Name
          }
        }

        # Distributions are per user, so this runs without elevation.
        Add-WorkerLog "   installing $distro..."
        $result = Invoke-WorkerWsl -Arguments @('--install', $distro, '--no-launch')
        if ($result.ExitCode -eq 0) {
          Add-WorkerLog "   $distro installed. Open it from the Start menu to create your Linux user."
          return
        }

        if ($justInstalled) {
          # WSL was just turned on and needs a restart first: finish at the next sign-in.
          if (-not (Test-Path -LiteralPath $RunOnceKey)) {
            New-Item -Path $RunOnceKey -Force | Out-Null
          }
          $command = "`"$(Join-Path $env:SystemRoot 'System32\wsl.exe')`" --install $distro"
          New-ItemProperty -LiteralPath $RunOnceKey -Name 'w11-setup-ubuntu' -PropertyType String -Value $command -Force | Out-Null
          Add-WorkerLog "   restart Windows to finish: $distro installs at the next sign-in and asks for your Linux user."
          return
        }

        $detail = ($result.Output -split '\r?\n' | Where-Object { $_.Trim() } | Select-Object -Last 1)
        throw "$distro install failed with code $($result.ExitCode). $detail"
      }

      function Rename-WorkerComputer {
        param(
          [Parameter(Mandatory = $true)][string]$NewName,
          [string]$CurrentName = [System.Net.Dns]::GetHostName()
        )

        if ($NewName -notmatch '^(?=.{1,15}$)(?![0-9]+$)(?!-)[A-Za-z0-9-]+(?<!-)$') {
          throw "'$NewName' is not a valid computer name."
        }
        if ($CurrentName -ceq $NewName) {
          Add-WorkerLog "   the computer is already named $NewName."
          return $false
        }

        # Windows PowerShell has Rename-Computer in every version; the name was validated above.
        $command = "Rename-Computer -NewName '$NewName' -Force -ErrorAction Stop -WarningAction SilentlyContinue"
        $arguments = @('-NoProfile', '-NonInteractive', '-Command', $command)
        $powershellPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $isAdmin = ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if ($isAdmin) {
          $process = Start-Process -FilePath $powershellPath -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru
        } else {
          Add-WorkerLog '   asking for administrator permission...'
          $process = Start-Process -FilePath $powershellPath -ArgumentList $arguments -Verb RunAs -WindowStyle Hidden -Wait -PassThru
        }
        if ($process.ExitCode -ne 0) {
          throw "Rename-Computer failed with code $($process.ExitCode)."
        }
        Add-WorkerLog "   renamed from $CurrentName to $NewName. It applies after a restart."
        return $true
      }

      function Set-WorkerGitConfig {
        param(
          [Parameter(Mandatory = $true)]$Config,
          [string]$GitPath,
          [string]$ConfigFile
        )

        if (-not $GitPath) {
          # Git may have been installed a moment ago, before PATH was refreshed.
          $command = Get-Command git -ErrorAction SilentlyContinue
          if ($command) {
            $GitPath = $command.Source
          } else {
            $GitPath = @(
              (Join-Path $env:ProgramFiles 'Git\cmd\git.exe'),
              (Join-Path $env:LOCALAPPDATA 'Programs\Git\cmd\git.exe')
            ) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
          }
        }
        if (-not $GitPath) {
          throw 'Git was not found. Select Git in Development, or install it first.'
        }

        $scope = if ($ConfigFile) { @('--file', $ConfigFile) } else { @('--global') }
        $values = [ordered]@{
          'user.name'          = [string]$Config.Name
          'user.email'         = [string]$Config.Email
          'init.defaultBranch' = [string]$Config.Branch
          'core.autocrlf'      = 'true'
        }
        foreach ($key in $values.Keys) {
          $output = & $GitPath config @scope $key $values[$key] 2>&1 | Out-String
          if ($LASTEXITCODE -ne 0) {
            throw "git config $key failed: $($output.Trim())"
          }
        }
        Add-WorkerLog "   set user.name, user.email, init.defaultBranch ($($Config.Branch)) and core.autocrlf (true)."
      }

      function Install-WorkerCursor {
        param(
          [Parameter(Mandatory = $true)][string]$SourceDir,
          [Parameter(Mandatory = $true)][string]$TargetDir,
          [string]$SchemeName = 'W11 Cursor Dark Free by Jepri Creations',
          [string]$RegistryPath = 'HKCU:\Control Panel\Cursors',
          [switch]$SkipApply
        )

        # Registry value name -> file. The scheme string lists them in this exact order.
        $roles = [ordered]@{
          Arrow = 'arrow.cur'; Help = 'help.cur'; AppStarting = 'appstarting.ani'; Wait = 'wait.ani'
          Crosshair = 'crosshair.cur'; IBeam = 'ibeam.cur'; NWPen = 'nwpen.cur'; No = 'no.cur'
          SizeNS = 'sizens.cur'; SizeWE = 'sizewe.cur'; SizeNWSE = 'sizenwse.cur'; SizeNESW = 'sizenesw.cur'
          SizeAll = 'sizeall.cur'; UpArrow = 'uparrow.cur'; Hand = 'hand.cur'; Pin = 'pin.cur'; Person = 'person.cur'
        }

        foreach ($file in $roles.Values) {
          if (-not (Test-Path -LiteralPath (Join-Path $SourceDir $file))) {
            throw "cursor file not found: $file"
          }
        }

        # Per-user folder: no administrator permission needed.
        if (-not (Test-Path -LiteralPath $TargetDir)) {
          New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
        }
        foreach ($file in $roles.Values) {
          Copy-Item -LiteralPath (Join-Path $SourceDir $file) -Destination (Join-Path $TargetDir $file) -Force
        }
        Add-WorkerLog "   copied the cursor files to $TargetDir"

        if (-not (Test-Path -LiteralPath $RegistryPath)) {
          New-Item -Path $RegistryPath -Force | Out-Null
        }
        foreach ($role in $roles.Keys) {
          New-ItemProperty -LiteralPath $RegistryPath -Name $role -PropertyType ExpandString -Value (Join-Path $TargetDir $roles[$role]) -Force | Out-Null
        }
        Set-ItemProperty -LiteralPath $RegistryPath -Name '(default)' -Value $SchemeName
        New-ItemProperty -LiteralPath $RegistryPath -Name 'Scheme Source' -PropertyType DWord -Value 1 -Force | Out-Null

        # Saved scheme, so it shows in Mouse properties > Pointers.
        $schemesPath = Join-Path $RegistryPath 'Schemes'
        if (-not (Test-Path -LiteralPath $schemesPath)) {
          New-Item -Path $schemesPath -Force | Out-Null
        }
        $schemeValue = (@($roles.Values | ForEach-Object { Join-Path $TargetDir $_ })) -join ','
        New-ItemProperty -LiteralPath $schemesPath -Name $SchemeName -PropertyType ExpandString -Value $schemeValue -Force | Out-Null

        if ($SkipApply) {
          return
        }
        # Reload the cursors now (SPI_SETCURSORS), without signing out.
        if (-not ('W11Setup.CursorNative' -as [type])) {
          Add-Type -Namespace W11Setup -Name CursorNative -MemberDefinition @'
[DllImport("user32.dll", SetLastError = true)]
public static extern bool SystemParametersInfo(uint uiAction, uint uiParam, System.IntPtr pvParam, uint fWinIni);
'@
        }
        $SPI_SETCURSORS = 0x0057
        $SPIF_UPDATEINIFILE_SENDCHANGE = 0x03
        if (-not [W11Setup.CursorNative]::SystemParametersInfo($SPI_SETCURSORS, 0, [IntPtr]::Zero, $SPIF_UPDATEINIFILE_SENDCHANGE)) {
          Add-WorkerLog '   cursor saved; it shows after you sign out and back in.'
          return
        }
        Add-WorkerLog "   applied $SchemeName."
      }

      function Invoke-WorkerStarshipSetup {
        param(
          [Parameter(Mandatory = $true)][string]$StarshipPath,
          [Parameter(Mandatory = $true)][string[]]$ProfilePaths,
          [Parameter(Mandatory = $true)][string]$ConfigPath
        )

        $utf8 = New-Object System.Text.UTF8Encoding $false
        $initLine = 'if (Get-Command starship -ErrorAction SilentlyContinue) { Invoke-Expression (&starship init powershell) }'

        # 1. Load Starship in Windows PowerShell and PowerShell 7.
        foreach ($profilePath in $ProfilePaths) {
          $current = ''
          if (Test-Path -LiteralPath $profilePath) {
            $current = [System.IO.File]::ReadAllText($profilePath)
          }
          if ($current -match 'starship\s+init') {
            Add-WorkerLog "   profile already loads Starship: $profilePath"
            continue
          }
          $directory = Split-Path -Parent $profilePath
          if (-not (Test-Path -LiteralPath $directory)) {
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
          }
          $prefix = if ($current -and -not $current.EndsWith("`n")) { [Environment]::NewLine } else { '' }
          [System.IO.File]::AppendAllText($profilePath, $prefix + $initLine + [Environment]::NewLine, $utf8)
          Add-WorkerLog "   added Starship to $profilePath"
        }

        # 2. Default theme: the nerd-font-symbols preset, only if there is no config yet.
        if (Test-Path -LiteralPath $ConfigPath) {
          Add-WorkerLog "   kept the existing $ConfigPath"
        } else {
          $configDirectory = Split-Path -Parent $ConfigPath
          if (-not (Test-Path -LiteralPath $configDirectory)) {
            New-Item -ItemType Directory -Path $configDirectory -Force | Out-Null
          }
          $presetOutput = & $StarshipPath preset nerd-font-symbols -o $ConfigPath 2>&1 | Out-String
          if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $ConfigPath)) {
            # No blank line before each prompt. Top-level keys must come before
            # the first [table], so this goes at the start of the file.
            $config = [System.IO.File]::ReadAllText($ConfigPath)
            $config = "add_newline = false" + [Environment]::NewLine + [Environment]::NewLine + $config
            [System.IO.File]::WriteAllText($ConfigPath, $config, $utf8)
            Add-WorkerLog "   created $ConfigPath with the nerd-font-symbols preset."
          } else {
            throw "starship preset failed: $($presetOutput.Trim())"
          }
        }

      }

      function Invoke-WorkerTerminalSetup {
        param(
          [Parameter(Mandatory = $true)][string]$TerminalSettingsPath,
          # Empty: leave the font alone (Starship and its Nerd Font were not set up).
          [string]$FontFace = ''
        )

        # Color schemes; the first one becomes the default. Omni Dracula Traditional
        # Contrast uses the terminal colors of the VS Code theme
        # thiagolciobittencourt.omni-dracula-theme.
        $colorSchemes = @(
          [pscustomobject][ordered]@{
            name                = 'Omni Dracula Traditional Contrast'
            background          = '#1B1F2A'
            foreground          = '#F8F8F2'
            cursorColor         = '#F8F8F2'
            selectionBackground = '#44475A'
            black               = '#21222C'
            red                 = '#FF5555'
            green               = '#50FA7B'
            yellow              = '#F1FA8C'
            blue                = '#BD93F9'
            purple              = '#FF79C6'
            cyan                = '#8BE9FD'
            white               = '#F8F8F2'
            brightBlack         = '#6272A4'
            brightRed           = '#FF6E6E'
            brightGreen         = '#69FF94'
            brightYellow        = '#FFFFA5'
            brightBlue          = '#D6ACFF'
            brightPurple        = '#FF92DF'
            brightCyan          = '#A4FFFF'
            brightWhite         = '#FFFFFF'
          }
        )
        $defaultScheme = $colorSchemes[0].name

        # Window theme so the tab row matches VS Code too (editorGroupHeader.tabsBackground);
        # the color scheme only covers the text area.
        $windowTheme = [pscustomobject][ordered]@{
          name   = 'Omni Dracula'
          window = [pscustomobject][ordered]@{ applicationTheme = 'dark' }
          tabRow = [pscustomobject][ordered]@{ background = '#191A21FF'; unfocusedBackground = '#191A21FF' }
          tab    = [pscustomobject][ordered]@{ background = 'terminalBackground'; unfocusedBackground = '#191A21FF'; showCloseButton = 'hover' }
        }
        # Schemes and window themes an earlier version of this setup added; removed.
        $replacedThemes = @('Catppuccin Mocha')
        $removedSchemes = @('Catppuccin Mocha', 'Tokyo Night')

        $utf8 = New-Object System.Text.UTF8Encoding $false
        $terminalDirectory = Split-Path -Parent $TerminalSettingsPath
        $terminalPackage = Split-Path -Parent $terminalDirectory
        if (-not (Test-Path -LiteralPath $terminalPackage)) {
          Add-WorkerLog '   Windows Terminal not found; skipped its settings.'
          return
        }

        if (Test-Path -LiteralPath $TerminalSettingsPath) {
          $raw = [System.IO.File]::ReadAllText($TerminalSettingsPath)
          try {
            $settings = $raw | ConvertFrom-Json
          } catch {
            Add-WorkerLog '   could not read the Windows Terminal settings; left them unchanged.'
            return
          }
        } else {
          # Never opened yet: Windows Terminal fills in the rest on first launch.
          $settings = [pscustomobject]@{}
        }

        if (-not $settings.PSObject.Properties['profiles']) {
          $settings | Add-Member -NotePropertyName profiles -NotePropertyValue ([pscustomobject]@{})
        }
        if ($settings.profiles -is [System.Array]) {
          Add-WorkerLog '   Windows Terminal uses an old settings layout; left it unchanged.'
          return
        }
        $changed = $false
        if (-not $settings.profiles.PSObject.Properties['defaults']) {
          $settings.profiles | Add-Member -NotePropertyName defaults -NotePropertyValue ([pscustomobject]@{})
        }
        $defaults = $settings.profiles.defaults

        # Color schemes: add or refresh them, and make the first one the default.
        if (-not $settings.PSObject.Properties['schemes']) {
          $settings | Add-Member -NotePropertyName schemes -NotePropertyValue @()
        }
        $managedNames = @($colorSchemes | ForEach-Object { $_.name })
        $keptSchemes = @($settings.schemes | Where-Object { $_ -and $managedNames -notcontains $_.name -and $removedSchemes -notcontains $_.name })
        if (@($settings.schemes | Where-Object { $_ -and $removedSchemes -contains $_.name }).Count -gt 0) {
          $changed = $true
        }
        foreach ($scheme in $colorSchemes) {
          $existing = @($settings.schemes | Where-Object { $_ -and $_.name -eq $scheme.name }) | Select-Object -First 1
          $sameScheme = [bool]$existing
          foreach ($property in $scheme.PSObject.Properties) {
            if (-not $sameScheme) { break }
            $sameScheme = $existing.PSObject.Properties[$property.Name] -and ([string]$existing.($property.Name) -eq [string]$property.Value)
          }
          if (-not $sameScheme) {
            $changed = $true
          }
        }
        $settings.schemes = @($keptSchemes) + @($colorSchemes)
        $currentScheme = if ($defaults.PSObject.Properties['colorScheme']) { $defaults.colorScheme } else { $null }
        if ($currentScheme -is [string] -and $currentScheme -eq $defaultScheme) {
          Add-WorkerLog "   Windows Terminal already uses the $defaultScheme colors."
        } else {
          $defaults | Add-Member -NotePropertyName colorScheme -NotePropertyValue $defaultScheme -Force
          $changed = $true
          Add-WorkerLog "   set the Windows Terminal colors to $defaultScheme."
        }

        # Window theme (tab row and tabs)
        if (-not $settings.PSObject.Properties['themes']) {
          $settings | Add-Member -NotePropertyName themes -NotePropertyValue @()
        }
        $existingTheme = @($settings.themes | Where-Object { $_ -and $_.name -eq $windowTheme.name }) | Select-Object -First 1
        $otherThemes = @($settings.themes | Where-Object { $_ -and $_.name -ne $windowTheme.name -and $replacedThemes -notcontains $_.name })
        $hadReplaced = @($settings.themes | Where-Object { $_ -and $replacedThemes -contains $_.name }).Count -gt 0
        $sameTheme = $existingTheme -and (($existingTheme | ConvertTo-Json -Depth 5 -Compress) -eq ($windowTheme | ConvertTo-Json -Depth 5 -Compress))
        $currentTheme = if ($settings.PSObject.Properties['theme']) { $settings.theme } else { $null }
        if ($sameTheme -and -not $hadReplaced -and $currentTheme -is [string] -and $currentTheme -eq $windowTheme.name) {
          Add-WorkerLog "   Windows Terminal already uses the $($windowTheme.name) window theme."
        } else {
          $settings.themes = @($otherThemes) + $windowTheme
          $settings | Add-Member -NotePropertyName theme -NotePropertyValue $windowTheme.name -Force
          $changed = $true
          Add-WorkerLog "   set the Windows Terminal window theme to $($windowTheme.name)."
        }

        # Font
        if ($FontFace) {
          if (-not $defaults.PSObject.Properties['font']) {
            $defaults | Add-Member -NotePropertyName font -NotePropertyValue ([pscustomobject]@{})
          }
          $currentFace = if ($defaults.font.PSObject.Properties['face']) { [string]$defaults.font.face } else { '' }
          if ($currentFace -eq $FontFace) {
            Add-WorkerLog "   Windows Terminal already uses $FontFace."
          } elseif ($currentFace) {
            Add-WorkerLog "   Windows Terminal uses $currentFace; kept it. Switch to $FontFace for the icons."
          } else {
            $defaults.font | Add-Member -NotePropertyName face -NotePropertyValue $FontFace -Force
            $changed = $true
            Add-WorkerLog "   set the Windows Terminal font to $FontFace."
          }
        }

        # -NoLogo. The guids are the fixed ones Windows Terminal gives these two
        # profiles, so an entry added before its first launch merges with them.
        if (-not $settings.profiles.PSObject.Properties['list']) {
          $settings.profiles | Add-Member -NotePropertyName list -NotePropertyValue @()
        }
        $shells = @(
          @{ Guid = '{574e775e-4f2a-5b96-ac1e-a2962a402336}'; Source = 'Windows.Terminal.PowershellCore'; Command = 'pwsh.exe -NoLogo' }
          @{ Guid = '{61c54bbd-c2c6-5271-96e7-009a87ff44bf}'; Source = $null; Command = '%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe -NoLogo' }
        )
        $list = @($settings.profiles.list)
        foreach ($shell in $shells) {
          $entry = $list | Where-Object { $_.PSObject.Properties['guid'] -and $_.guid -eq $shell.Guid } | Select-Object -First 1
          if (-not $entry) {
            $entry = [pscustomobject]@{ guid = $shell.Guid }
            if ($shell.Source) {
              $entry | Add-Member -NotePropertyName source -NotePropertyValue $shell.Source
            }
            $list += $entry
          }
          $commandLine = if ($entry.PSObject.Properties['commandline']) { [string]$entry.commandline } else { '' }
          if ($commandLine -match '(?i)(^|\s)-nologo(\s|$)') {
            continue
          }
          if (-not $commandLine) {
            $commandLine = $shell.Command
          } elseif ($commandLine -match '(?i)(pwsh|powershell)(\.exe)?"?(\s|$)') {
            $commandLine = $commandLine.TrimEnd() + ' -NoLogo'
          } else {
            # A custom command that is not PowerShell: leave it alone.
            continue
          }
          $entry | Add-Member -NotePropertyName commandline -NotePropertyValue $commandLine -Force
          $changed = $true
          Add-WorkerLog "   Windows Terminal opens $commandLine"
        }
        $settings.profiles.list = $list

        if (-not $changed) {
          return
        }
        if (Test-Path -LiteralPath $TerminalSettingsPath) {
          Copy-Item -LiteralPath $TerminalSettingsPath -Destination "$TerminalSettingsPath.bak" -Force
        } elseif (-not (Test-Path -LiteralPath $terminalDirectory)) {
          New-Item -ItemType Directory -Path $terminalDirectory -Force | Out-Null
        }
        [System.IO.File]::WriteAllText($TerminalSettingsPath, ($settings | ConvertTo-Json -Depth 32), $utf8)
      }

      try {
        $listText = ''
        if (Get-Command winget -ErrorAction SilentlyContinue) {
          $listText = & winget list --accept-source-agreements --disable-interactivity 2>&1 | Out-String
        }

        $setupStarship = @($Packages | Where-Object { $_.Id -eq 'Starship.Starship' }).Count -gt 0
        $setupTerminal = $setupStarship -or @($Packages | Where-Object { $_.Id -eq 'Microsoft.WindowsTerminal' }).Count -gt 0
        $terminalFont = ''
        $setupWsl = @($Packages | Where-Object { $_.Id -eq 'Docker.DockerDesktop' }).Count -gt 0

        $totalSteps = $Packages.Count
        if ($RunDebloat) { $totalSteps += 1 }
        if ($setupStarship) { $totalSteps += 1 }
        if ($setupTerminal) { $totalSteps += 1 }
        if ($EnableDeveloperMode) { $totalSteps += 1 }
        if ($GitConfig) { $totalSteps += 1 }
        if ($NewComputerName) { $totalSteps += 1 }
        if ($InstallCursor) { $totalSteps += 1 }
        if ($setupWsl) { $totalSteps += 1 }
        if ($totalSteps -lt 1) { $totalSteps = 1 }

        $completed = 0
        $failures = 0

        # Before the packages, so Docker Desktop finds WSL2 ready.
        if ($setupWsl) {
          $State.Title = 'Setting up WSL2 and Ubuntu...'
          Add-WorkerLog '-> WSL2 + Ubuntu LTS'
          try {
            Install-WorkerWsl
          } catch {
            $failures += 1
            $message = $_.Exception.Message
            if ($_.Exception -is [System.ComponentModel.Win32Exception] -or $message -match 'canceled|cancelled') {
              $message = 'administrator permission was not granted.'
            }
            Add-WorkerLog "   WSL failed: $message"
          }
          $completed += 1
          $State.Progress = [math]::Round(($completed / $totalSteps) * 100, 0)
        }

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
              '--source', $(if ($package.Source) { [string]$package.Source } else { 'winget' }),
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

        if ($setupStarship) {
          $State.Title = 'Setting up Starship...'
          Add-WorkerLog '-> Starship prompt'
          try {
            # winget does not refresh PATH in this session, so look in the install folder too.
            $starshipPath = @(
              (Get-Command starship -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source)
              (Join-Path $env:ProgramFiles 'starship\bin\starship.exe')
            ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1

            if (-not $starshipPath) {
              $failures += 1
              Add-WorkerLog '   Starship was not found; skipped its setup.'
            } else {
              $fontId = 'DEVCOM.JetBrainsMonoNerdFont'
              if ($listText -match [regex]::Escape($fontId)) {
                Add-WorkerLog '   JetBrainsMono Nerd Font already installed.'
              } else {
                $fontResult = Invoke-WorkerWinget -Arguments @(
                  'install', '--id', $fontId, '--exact', '--source', 'winget', '--silent',
                  '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity'
                )
                if (@(0, -1978335189, -1978335212) -contains $fontResult.ExitCode) {
                  Add-WorkerLog '   installed JetBrainsMono Nerd Font.'
                } else {
                  $failures += 1
                  Add-WorkerLog "   JetBrainsMono Nerd Font failed with code $($fontResult.ExitCode)."
                }
              }

              $documents = [Environment]::GetFolderPath('MyDocuments')
              $configPath = if ($env:STARSHIP_CONFIG) { $env:STARSHIP_CONFIG } else { Join-Path $env:USERPROFILE '.config\starship.toml' }
              Invoke-WorkerStarshipSetup -StarshipPath $starshipPath -ConfigPath $configPath -ProfilePaths @(
                (Join-Path $documents 'PowerShell\Microsoft.PowerShell_profile.ps1')
                (Join-Path $documents 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1')
              )
              $terminalFont = 'JetBrainsMono Nerd Font'
              Add-WorkerLog '   open a new terminal to see the new prompt.'
            }
          } catch {
            $failures += 1
            Add-WorkerLog "   Starship setup failed: $($_.Exception.Message)"
          }
          $completed += 1
          $State.Progress = [math]::Round(($completed / $totalSteps) * 100, 0)
        }

        if ($setupTerminal) {
          $State.Title = 'Setting up Windows Terminal...'
          Add-WorkerLog '-> Windows Terminal settings'
          try {
            Invoke-WorkerTerminalSetup -FontFace $terminalFont -TerminalSettingsPath (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json')
          } catch {
            $failures += 1
            Add-WorkerLog "   Windows Terminal setup failed: $($_.Exception.Message)"
          }
          $completed += 1
          $State.Progress = [math]::Round(($completed / $totalSteps) * 100, 0)
        }

        if ($GitConfig) {
          $State.Title = 'Setting up Git...'
          Add-WorkerLog '-> Git config'
          try {
            Set-WorkerGitConfig -Config $GitConfig
          } catch {
            $failures += 1
            Add-WorkerLog "   Git config failed: $($_.Exception.Message)"
          }
          $completed += 1
          $State.Progress = [math]::Round(($completed / $totalSteps) * 100, 0)
        }

        if ($EnableDeveloperMode) {
          $State.Title = 'Turning on Developer Mode...'
          Add-WorkerLog '-> Windows Developer Mode'
          try {
            Enable-WorkerDeveloperMode
          } catch {
            $failures += 1
            $message = $_.Exception.Message
            if ($_.Exception -is [System.ComponentModel.Win32Exception] -or $message -match 'canceled|cancelled') {
              $message = 'administrator permission was not granted.'
            }
            Add-WorkerLog "   Developer Mode failed: $message"
          }
          $completed += 1
          $State.Progress = [math]::Round(($completed / $totalSteps) * 100, 0)
        }

        if ($InstallCursor) {
          $State.Title = 'Installing the mouse cursor...'
          Add-WorkerLog '-> W11 Cursor Dark'
          try {
            Install-WorkerCursor -SourceDir $CursorSource -TargetDir (Join-Path $env:LOCALAPPDATA 'Cursors\W11 Cursor Dark Free')
          } catch {
            $failures += 1
            Add-WorkerLog "   cursor failed: $($_.Exception.Message)"
          }
          $completed += 1
          $State.Progress = [math]::Round(($completed / $totalSteps) * 100, 0)
        }

        if ($NewComputerName) {
          $State.Title = 'Renaming the computer...'
          Add-WorkerLog "-> Computer name"
          try {
            if (Rename-WorkerComputer -NewName $NewComputerName) {
              $State.RestartRequired = $true
            }
          } catch {
            $failures += 1
            $message = $_.Exception.Message
            if ($_.Exception -is [System.ComponentModel.Win32Exception] -or $message -match 'canceled|cancelled') {
              $message = 'administrator permission was not granted.'
            }
            Add-WorkerLog "   rename failed: $message"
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
  [void]$worker.AddArgument($EnableDeveloperMode)
  [void]$worker.AddArgument($InstallCursor)
  [void]$worker.AddArgument((Join-Path $script:RuntimeRoot 'assets\cursors\w11-dark'))
  [void]$worker.AddArgument($GitConfig)
  [void]$worker.AddArgument($NewComputerName)

  $runspace = [runspacefactory]::CreateRunspace()
  $runspace.ApartmentState = 'MTA'
  $runspace.Open()
  $worker.Runspace = $runspace
  $script:InstallWorker = $worker
  $script:InstallRunspace = $runspace
  $script:InstallHandle = $worker.BeginInvoke()
}
