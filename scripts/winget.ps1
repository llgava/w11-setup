function Test-WingetAvailable {
  return [bool](Get-Command winget -ErrorAction SilentlyContinue)
}

function Get-WingetListText {
  $output = & winget list --accept-source-agreements --disable-interactivity 2>&1 | Out-String
  return $output
}

function Get-InstalledPackageMap {
  param(
    [Parameter(Mandatory = $true)]$Catalog
  )

  $map = @{}
  foreach ($group in $Catalog.groups) {
    foreach ($package in $group.packages) {
      $map[$package.id] = $false
    }
  }

  if (-not (Test-WingetAvailable)) {
    return $map
  }

  $listText = Get-WingetListText

  foreach ($packageId in @($map.Keys)) {
    $map[$packageId] = $listText -match [regex]::Escape($packageId)
  }

  return $map
}

function Invoke-WingetCommand {
  param(
    [Parameter(Mandatory = $true)][string[]]$Arguments
  )

  $output = & winget @Arguments 2>&1 | Out-String
  return [pscustomobject]@{
    ExitCode = $LASTEXITCODE
    Output   = $output
  }
}
