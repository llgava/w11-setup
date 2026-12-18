#Requires -Version 5.1
<#
.SYNOPSIS
  Graphical Windows 11 setup with package selection.

.DESCRIPTION
  Loads the setup modules, opens a WPF window to select or clear winget apps,
  and runs the installation with progress. Can be run locally or downloaded
  from GitHub.
#>

[CmdletBinding()]
param(
  [string]$CatalogPath,
  [switch]$SkipStaRelaunch,
  [switch]$ListOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:GitHubRepo = 'llgava/w11-setup'
$script:GitHubBranch = 'main'
$script:GitHubRawBase = "https://raw.githubusercontent.com/$($script:GitHubRepo)/refs/heads/$($script:GitHubBranch)"
$script:DebloatUrl = 'https://debloat.raphi.re/'
$script:InstallWorker = $null
$script:InstallRunspace = $null
$script:InstallHandle = $null
$script:ScanWorker = $null
$script:ScanRunspace = $null
$script:SetupFiles = @(
  'install.ps1'
  'catalog.json'
  'scripts/bootstrap.ps1'
  'scripts/winget.ps1'
  'scripts/ui.ps1'
  'scripts/ui.xaml'
  'scripts/setup.ps1'
  'assets/icons/winscp.png'
)

function Get-LocalRoot {
  if ($PSScriptRoot) {
    return $PSScriptRoot
  }

  if ($PSCommandPath) {
    return Split-Path -Parent $PSCommandPath
  }

  return $null
}

function Test-SetupRoot {
  param(
    [Parameter(Mandatory = $true)][string]$Root
  )

  foreach ($relativePath in $script:SetupFiles) {
    $fullPath = Join-Path $Root ($relativePath -replace '/', [IO.Path]::DirectorySeparatorChar)
    if (-not (Test-Path -LiteralPath $fullPath)) {
      return $false
    }
  }

  return $true
}

function Save-RemoteFile {
  param(
    [Parameter(Mandatory = $true)][string]$Uri,
    [Parameter(Mandatory = $true)][string]$Destination
  )

  $directory = Split-Path -Parent $Destination
  if ($directory -and -not (Test-Path -LiteralPath $directory)) {
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
  }

  Invoke-WebRequest -Uri $Uri -OutFile $Destination -UseBasicParsing
}

function Initialize-SetupRoot {
  $localRoot = Get-LocalRoot
  if ($localRoot -and (Test-SetupRoot -Root $localRoot)) {
    $script:RuntimeRoot = $localRoot
  } else {
    $tempRoot = Join-Path $env:TEMP 'w11-setup'
    foreach ($relativePath in $script:SetupFiles) {
      $destination = Join-Path $tempRoot ($relativePath -replace '/', [IO.Path]::DirectorySeparatorChar)
      $uri = "$($script:GitHubRawBase)/$relativePath"
      Save-RemoteFile -Uri $uri -Destination $destination
    }
    $script:RuntimeRoot = $tempRoot
  }

  if ($CatalogPath) {
    $script:CatalogFile = $CatalogPath
  } else {
    $script:CatalogFile = Join-Path $script:RuntimeRoot 'catalog.json'
  }
}

Initialize-SetupRoot

$scriptNames = @(
  'scripts/bootstrap.ps1'
  'scripts/winget.ps1'
  'scripts/ui.ps1'
  'scripts/setup.ps1'
)

foreach ($relativePath in $scriptNames) {
  $fullPath = Join-Path $script:RuntimeRoot ($relativePath -replace '/', [IO.Path]::DirectorySeparatorChar)
  if (-not (Test-Path -LiteralPath $fullPath)) {
    throw "Setup module not found: $fullPath"
  }
  . $fullPath
}

$relaunchExitCode = Restart-InStaIfNeeded -SkipStaRelaunch:$SkipStaRelaunch -CatalogPath $CatalogPath -ListOnly:$ListOnly
if ($null -ne $relaunchExitCode) {
  # return, not exit: under irm | iex, exit would close the user's terminal.
  $global:LASTEXITCODE = $relaunchExitCode
  return
}

$catalog = Read-Catalog
Show-SetupWindow -Catalog $catalog -ListOnly:$ListOnly
