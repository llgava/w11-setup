function Get-UiXamlPath {
  return Join-Path $script:RuntimeRoot 'scripts\ui.xaml'
}

function New-UiBrush {
  param(
    [Parameter(Mandatory = $true)][string]$Hex
  )

  $color = [System.Windows.Media.ColorConverter]::ConvertFromString($Hex)
  return New-Object System.Windows.Media.SolidColorBrush $color
}

function New-UiThickness {
  param(
    [Parameter(Mandatory = $true, Position = 0)]
    $Left,
    [Parameter(Position = 1)]
    $Top,
    [Parameter(Position = 2)]
    $Right,
    [Parameter(Position = 3)]
    $Bottom
  )

  if ($Left -is [System.Array] -and $PSBoundParameters.Count -eq 1) {
    $parts = @($Left)
    return New-Object System.Windows.Thickness ([double]$parts[0]), ([double]$parts[1]), ([double]$parts[2]), ([double]$parts[3])
  }

  if ($PSBoundParameters.ContainsKey('Top')) {
    return New-Object System.Windows.Thickness ([double]$Left), ([double]$Top), ([double]$Right), ([double]$Bottom)
  }

  $uniform = [double]$Left
  return New-Object System.Windows.Thickness $uniform
}

function Resolve-PackageIconUri {
  param(
    [string]$IconUrl
  )

  if ([string]::IsNullOrWhiteSpace($IconUrl)) {
    return $null
  }

  $trimmed = $IconUrl.Trim()
  if ($trimmed -match '^[a-zA-Z][a-zA-Z0-9+.-]*:') {
    return [Uri]$trimmed
  }

  $localPath = Join-Path $script:RuntimeRoot ($trimmed -replace '/', [IO.Path]::DirectorySeparatorChar)
  if (Test-Path -LiteralPath $localPath) {
    return [Uri](Resolve-Path -LiteralPath $localPath).Path
  }

  return $null
}

function Set-PackageCardIcon {
  param(
    [Parameter(Mandatory = $true)]$IconHost,
    [Parameter(Mandatory = $true)]$Fallback,
    [string]$IconUrl
  )

  $uri = Resolve-PackageIconUri -IconUrl $IconUrl
  if (-not $uri) {
    return
  }

  $image = New-Object System.Windows.Controls.Image
  $image.Width = 40
  $image.Height = 40
  $image.Stretch = 'Uniform'
  $image.SnapsToDevicePixels = $true
  [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($image, 'HighQuality')

  $bitmap = New-Object System.Windows.Media.Imaging.BitmapImage
  $bitmap.BeginInit()
  $bitmap.UriSource = $uri
  $bitmap.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
  $bitmap.CreateOptions = [System.Windows.Media.Imaging.BitmapCreateOptions]::IgnoreColorProfile
  $bitmap.DecodePixelWidth = 80
  $bitmap.EndInit()
  if ($bitmap.CanFreeze) {
    $bitmap.Freeze()
  }

  $image.Source = $bitmap
  $image.Add_ImageFailed({
      $Fallback.Visibility = 'Visible'
      $image.Visibility = 'Collapsed'
    }.GetNewClosure())

  $IconHost.Background = [System.Windows.Media.Brushes]::Transparent
  $IconHost.Child = $image
  $Fallback.Visibility = 'Collapsed'
}

function Get-UiAccentForKey {
  param(
    [Parameter(Mandatory = $true)][string]$Key
  )

  $palette = @(
    '#005FB8',
    '#0F7B0F',
    '#C239B3',
    '#CA5010',
    '#038387',
    '#8764B8',
    '#4F6BED'
  )
  $index = [math]::Abs($Key.GetHashCode()) % $palette.Count
  return $palette[$index]
}

function Get-SystemPrefersLightTheme {
  try {
    $value = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name 'AppsUseLightTheme' -ErrorAction Stop
    return ([int]$value.AppsUseLightTheme -ne 0)
  } catch {
    return $true
  }
}

function Resolve-SetupThemeName {
  param(
    [string]$Preference = 'system'
  )

  if ($Preference -eq 'light') {
    return 'light'
  }
  if ($Preference -eq 'dark') {
    return 'dark'
  }
  if (Get-SystemPrefersLightTheme) {
    return 'light'
  }
  return 'dark'
}

function Get-SetupThemePalette {
  param(
    [Parameter(Mandatory = $true)][string]$ThemeName
  )

  if ($ThemeName -eq 'dark') {
    return @{
      WindowBrush                  = '#202020'
      AccentBrush                  = '#60CDFF'
      AccentHoverBrush             = '#7BD5FF'
      AccentPressedBrush           = '#4CB6E0'
      PrimaryButtonForegroundBrush = '#003A5C'
      TextPrimaryBrush             = '#FFFFFF'
      TextSecondaryBrush           = '#C5C5C5'
      TextTertiaryBrush            = '#9D9D9D'
      CardBrush                    = '#2B2B2B'
      CardStrokeBrush              = '#3A3A3A'
      SidebarBrush                 = '#1C1C1C'
      LayerBrush                   = '#282828'
      ChromeStrokeBrush            = '#3A3A3A'
      ControlBrush                 = '#2D2D2D'
      ControlStrokeBrush           = '#4A4A4A'
      SecondaryHoverBrush          = '#3A3A3A'
      SecondaryPressedBrush        = '#333333'
      NavHoverBrush                = '#14FFFFFF'
      SelectedNavBrush             = '#24384C'
      CheckBoxFillBrush            = '#2B2B2B'
      CheckBoxStrokeBrush          = '#9D9D9D'
      ProgressTrackBrush           = '#3A3A3A'
      SuccessBrush                 = '#6CCB5F'
      DangerBrush                  = '#FF99A4'
    }
  }

  return @{
    WindowBrush                  = '#F3F3F3'
    AccentBrush                  = '#005FB8'
    AccentHoverBrush             = '#1A72C4'
    AccentPressedBrush           = '#185A9D'
    PrimaryButtonForegroundBrush = '#FFFFFF'
    TextPrimaryBrush             = '#1A1A1A'
    TextSecondaryBrush           = '#5D5D5D'
    TextTertiaryBrush            = '#8A8A8A'
    CardBrush                    = '#FFFFFF'
    CardStrokeBrush              = '#E5E5E5'
    SidebarBrush                 = '#F3F3F3'
    LayerBrush                   = '#FFFFFF'
    ChromeStrokeBrush            = '#E5E5E5'
    ControlBrush                 = '#FFFFFF'
    ControlStrokeBrush           = '#D1D1D1'
    SecondaryHoverBrush          = '#F5F5F5'
    SecondaryPressedBrush        = '#EBEBEB'
    NavHoverBrush                = '#0A000000'
    SelectedNavBrush             = '#E8F1FA'
    CheckBoxFillBrush            = '#FFFFFF'
    CheckBoxStrokeBrush          = '#616161'
    ProgressTrackBrush           = '#E5E5E5'
    SuccessBrush                 = '#0F7B0F'
    DangerBrush                  = '#C42B1C'
  }
}

function Set-ThemeResourceBrush {
  param(
    [Parameter(Mandatory = $true)]$Window,
    [Parameter(Mandatory = $true)][string]$Key,
    [Parameter(Mandatory = $true)][string]$Hex
  )

  $color = [System.Windows.Media.ColorConverter]::ConvertFromString($Hex)
  $existing = $Window.Resources[$Key]
  if ($existing -is [System.Windows.Media.SolidColorBrush] -and -not $existing.IsFrozen) {
    $existing.Color = $color
    return $existing
  }

  $brush = New-Object System.Windows.Media.SolidColorBrush $color
  $Window.Resources.Remove($Key)
  $Window.Resources.Add($Key, $brush)
  return $brush
}

function Set-SetupWindowChrome {
  param(
    [Parameter(Mandatory = $true)]$Window,
    [bool]$Dark = $false
  )

  try {
    if (-not ('W11Setup.DwmApi' -as [type])) {
      Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
namespace W11Setup {
  public static class DwmApi {
    [DllImport("dwmapi.dll")]
    public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
  }
}
"@
    }

    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper $Window).Handle
    if ($hwnd -eq [IntPtr]::Zero) {
      return
    }

    $cornerPreference = 2
    [void][W11Setup.DwmApi]::DwmSetWindowAttribute($hwnd, 33, [ref]$cornerPreference, 4)

    $darkMode = if ($Dark) { 1 } else { 0 }
    [void][W11Setup.DwmApi]::DwmSetWindowAttribute($hwnd, 20, [ref]$darkMode, 4)
  } catch {
  }
}

function Set-ThemedText {
  param(
    $Element,
    [Parameter(Mandatory = $true)][string]$BrushKey
  )

  if ($null -eq $Element -or -not $script:ThemeWindow) {
    return
  }

  $brush = $script:ThemeWindow.FindResource($BrushKey)
  if ($Element -is [System.Windows.Controls.TextBlock]) {
    $Element.Foreground = $brush
  }
}

function Update-ThemeCards {
  if (-not $script:ThemeWindow) {
    return
  }

  $window = $script:ThemeWindow
  $cardBrush = $window.FindResource('CardBrush')
  $strokeBrush = $window.FindResource('CardStrokeBrush')
  $primaryBrush = $window.FindResource('TextPrimaryBrush')
  $secondaryBrush = $window.FindResource('TextSecondaryBrush')
  $tertiaryBrush = $window.FindResource('TextTertiaryBrush')

  if ($script:ThemeNavButtons) {
    $navButtonsToTheme = @($script:ThemeNavButtons.Values)
  } else {
    $navButtonsToTheme = @()
  }

  foreach ($button in $navButtonsToTheme) {
    if ($button.Content -is [System.Windows.Controls.StackPanel]) {
      foreach ($child in $button.Content.Children) {
        if ($child -is [System.Windows.Controls.TextBlock]) {
          $child.Foreground = $primaryBrush
        }
      }
    }
    Set-NavButtonState -Button $button -Selected ($button.Tag -eq $script:ThemePageId)
  }

  $categoryTilesToTheme = if ($script:ThemeCategoryTiles) { @($script:ThemeCategoryTiles.Values) } else { @() }
  foreach ($tile in $categoryTilesToTheme) {
    $tile.Background = $cardBrush
    $tile.BorderBrush = $strokeBrush
    $layout = $tile.Child
    if ($layout -and $layout.Children.Count -ge 2) {
      $textStack = $layout.Children[1]
      if ($textStack.Children.Count -ge 1) {
        $textStack.Children[0].Foreground = $primaryBrush
      }
      if ($textStack.Children.Count -ge 2) {
        $textStack.Children[1].Foreground = $secondaryBrush
      }
    }
  }

  $packageChecksToTheme = if ($script:ThemePackageChecks) { @($script:ThemePackageChecks.Values) } else { @() }
  foreach ($entry in $packageChecksToTheme) {
    $entry.Card.Background = $cardBrush
    $entry.Card.BorderBrush = $strokeBrush
    $layout = $entry.Card.Child
    if ($layout) {
      foreach ($child in $layout.Children) {
        if ($child -is [System.Windows.Controls.StackPanel] -and $child.Children.Count -ge 2) {
          $child.Children[0].Foreground = $primaryBrush
          $child.Children[1].Foreground = $secondaryBrush
        }
      }
    }
    if ($entry.Status.Text -eq 'Already installed') {
      $entry.Status.Foreground = $window.FindResource('SuccessBrush')
    } elseif ($entry.Status.Text -eq 'Not installed') {
      $entry.Status.Foreground = $tertiaryBrush
    } else {
      $entry.Status.Foreground = $tertiaryBrush
    }
  }

  $groupCardsToTheme = if ($script:ThemeGroupCards) { @($script:ThemeGroupCards.Values) } else { @() }
  foreach ($section in $groupCardsToTheme) {
    if ($section.Children.Count -ge 1) {
      $section.Children[0].Foreground = $primaryBrush
    }
    if ($section.Children.Count -ge 2) {
      $section.Children[1].Foreground = $secondaryBrush
    }
  }

  $optionsPanel = $window.FindName('OptionsPanel')
  if ($optionsPanel) {
    foreach ($card in $optionsPanel.Children) {
      $card.Background = $cardBrush
      $card.BorderBrush = $strokeBrush
      $layout = $card.Child
      if ($layout) {
        foreach ($child in $layout.Children) {
          if ($child -is [System.Windows.Controls.StackPanel] -and $child.Children.Count -ge 2) {
            $child.Children[0].Foreground = $primaryBrush
            $child.Children[1].Foreground = $secondaryBrush
          }
        }
      }
    }
  }

  $wingetStatus = $window.FindName('WingetStatusText')
  if ($wingetStatus) {
    if ($wingetStatus.Text -eq 'Available') {
      $wingetStatus.Foreground = $window.FindResource('SuccessBrush')
    } elseif ($wingetStatus.Text -eq 'Not found') {
      $wingetStatus.Foreground = $window.FindResource('DangerBrush')
    } else {
      $wingetStatus.Foreground = $primaryBrush
    }
  }
}

function Apply-SetupTheme {
  param(
    [Parameter(Mandatory = $true)]$Window,
    [string]$Preference = 'system'
  )

  $themeName = Resolve-SetupThemeName -Preference $Preference
  $palette = Get-SetupThemePalette -ThemeName $themeName
  $script:ThemeName = $themeName
  $script:ThemePreference = $Preference

  foreach ($key in @($palette.Keys)) {
    if ($Window.Resources.Contains($key)) {
      [void](Set-ThemeResourceBrush -Window $Window -Key $key -Hex $palette[$key])
    }
  }

  $Window.Background = $Window.FindResource('WindowBrush')
  $Window.Foreground = $Window.FindResource('TextPrimaryBrush')
  Set-SetupWindowChrome -Window $Window -Dark:($themeName -eq 'dark')
  Update-ThemeCards
}

function Set-NavButtonState {
  param(
    [Parameter(Mandatory = $true)]$Button,
    [Parameter(Mandatory = $true)][bool]$Selected
  )

  $selectedBrush = if ($script:ThemeWindow) {
    $script:ThemeWindow.FindResource('SelectedNavBrush')
  } else {
    New-UiBrush '#E8F1FA'
  }

  $Button.Background = if ($Selected) {
    $selectedBrush
  } else {
    [System.Windows.Media.Brushes]::Transparent
  }
  $Button.FontWeight = if ($Selected) { 'SemiBold' } else { 'Normal' }
}

function New-NavButton {
  param(
    [Parameter(Mandatory = $true)]$Window,
    [Parameter(Mandatory = $true)][string]$Id,
    [Parameter(Mandatory = $true)][string]$Glyph,
    [Parameter(Mandatory = $true)][string]$Label
  )

  $button = New-Object System.Windows.Controls.Button
  $button.Style = $Window.FindResource('NavButtonStyle')
  $button.Tag = $Id
  $button.HorizontalAlignment = 'Stretch'

  $content = New-Object System.Windows.Controls.StackPanel
  $content.Orientation = 'Horizontal'

  $icon = New-Object System.Windows.Controls.TextBlock
  $icon.Text = $Glyph
  $icon.FontFamily = New-Object System.Windows.Media.FontFamily 'Segoe Fluent Icons, Segoe MDL2 Assets'
  $icon.FontSize = 16
  $icon.Width = 28
  $icon.VerticalAlignment = 'Center'
  $icon.Foreground = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('TextPrimaryBrush') } else { New-UiBrush '#1A1A1A' }

  $text = New-Object System.Windows.Controls.TextBlock
  $text.Text = $Label
  $text.VerticalAlignment = 'Center'
  $text.Foreground = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('TextPrimaryBrush') } else { New-UiBrush '#1A1A1A' }

  $content.Children.Add($icon) | Out-Null
  $content.Children.Add($text) | Out-Null
  $button.Content = $content
  return $button
}

function New-HomeCategoryCard {
  param(
    [Parameter(Mandatory = $true)][string]$Id,
    [Parameter(Mandatory = $true)][string]$Title,
    [Parameter(Mandatory = $true)][string]$Description,
    [Parameter(Mandatory = $true)][string]$Glyph,
    [Parameter(Mandatory = $true)][string]$Accent
  )

  $card = New-Object System.Windows.Controls.Border
  $card.Width = 220
  $card.Height = 168
  $card.Margin = New-UiThickness 0, 0, 12, 12
  $card.Padding = New-UiThickness 16
  $card.Background = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('CardBrush') } else { New-UiBrush '#FFFFFF' }
  $card.BorderBrush = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('CardStrokeBrush') } else { New-UiBrush '#E5E5E5' }
  $card.BorderThickness = New-UiThickness 1
  $card.CornerRadius = New-Object System.Windows.CornerRadius 8
  $card.Cursor = [System.Windows.Input.Cursors]::Hand
  $card.Tag = $Id

  $layout = New-Object System.Windows.Controls.DockPanel

  $iconHost = New-Object System.Windows.Controls.Border
  $iconHost.Width = 40
  $iconHost.Height = 40
  $iconHost.CornerRadius = New-Object System.Windows.CornerRadius 8
  $iconHost.Background = New-UiBrush $Accent
  $iconHost.HorizontalAlignment = 'Left'

  $icon = New-Object System.Windows.Controls.TextBlock
  $icon.Text = $Glyph
  $icon.FontFamily = New-Object System.Windows.Media.FontFamily 'Segoe Fluent Icons, Segoe MDL2 Assets'
  $icon.Foreground = [System.Windows.Media.Brushes]::White
  $icon.FontSize = 18
  $icon.HorizontalAlignment = 'Center'
  $icon.VerticalAlignment = 'Center'
  $iconHost.Child = $icon

  [System.Windows.Controls.DockPanel]::SetDock($iconHost, 'Top')
  $layout.Children.Add($iconHost) | Out-Null

  $textStack = New-Object System.Windows.Controls.StackPanel
  $textStack.Margin = New-UiThickness 0, 14, 0, 0

  $titleText = New-Object System.Windows.Controls.TextBlock
  $titleText.Text = $Title
  $titleText.FontWeight = 'SemiBold'
  $titleText.FontSize = 15
  $titleText.Foreground = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('TextPrimaryBrush') } else { New-UiBrush '#1A1A1A' }

  $descriptionText = New-Object System.Windows.Controls.TextBlock
  $descriptionText.Text = $Description
  $descriptionText.Foreground = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('TextSecondaryBrush') } else { New-UiBrush '#5D5D5D' }
  $descriptionText.TextWrapping = 'Wrap'
  $descriptionText.Margin = New-UiThickness 0, 6, 0, 0
  $descriptionText.FontSize = 12

  $textStack.Children.Add($titleText) | Out-Null
  $textStack.Children.Add($descriptionText) | Out-Null
  $layout.Children.Add($textStack) | Out-Null

  $card.Child = $layout
  return $card
}

function New-PackageCard {
  param(
    [Parameter(Mandatory = $true)]$Package,
    [Parameter(Mandatory = $true)]$PackageChecks,
    [Parameter(Mandatory = $true)][string]$GroupId
  )

  $item = New-Object System.Windows.Controls.Border
  $item.Width = 248
  $item.Margin = New-UiThickness 0, 0, 12, 12
  $item.Padding = New-UiThickness 16
  $item.Background = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('CardBrush') } else { New-UiBrush '#FFFFFF' }
  $item.BorderBrush = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('CardStrokeBrush') } else { New-UiBrush '#E5E5E5' }
  $item.BorderThickness = New-UiThickness 1
  $item.CornerRadius = New-Object System.Windows.CornerRadius 8
  $item.Cursor = [System.Windows.Input.Cursors]::Hand
  $item.Tag = $Package.id

  $itemLayout = New-Object System.Windows.Controls.DockPanel

  $accent = Get-UiAccentForKey -Key ([string]$Package.id)
  $iconHost = New-Object System.Windows.Controls.Border
  $iconHost.Width = 40
  $iconHost.Height = 40
  $iconHost.CornerRadius = New-Object System.Windows.CornerRadius 8
  $iconHost.Background = New-UiBrush $accent
  $iconHost.Margin = New-UiThickness 0, 0, 12, 0
  $iconHost.VerticalAlignment = 'Top'
  $iconHost.ClipToBounds = $true
  [System.Windows.Controls.DockPanel]::SetDock($iconHost, 'Left')

  $initials = New-Object System.Windows.Controls.TextBlock
  $name = [string]$Package.name
  $initials.Text = if ($name.Length -gt 0) { $name.Substring(0, 1).ToUpperInvariant() } else { '?' }
  $initials.Foreground = [System.Windows.Media.Brushes]::White
  $initials.FontWeight = 'SemiBold'
  $initials.FontSize = 16
  $initials.HorizontalAlignment = 'Center'
  $initials.VerticalAlignment = 'Center'
  $iconHost.Child = $initials

  $iconUrl = $null
  if ($Package.PSObject.Properties.Name -contains 'iconUrl') {
    $iconUrl = [string]$Package.iconUrl
  }
  try {
    Set-PackageCardIcon -IconHost $iconHost -Fallback $initials -IconUrl $iconUrl
  } catch {
    $iconHost.Background = New-UiBrush $accent
    $iconHost.Child = $initials
    $initials.Visibility = 'Visible'
  }

  $itemLayout.Children.Add($iconHost) | Out-Null

  $check = New-Object System.Windows.Controls.CheckBox
  $check.IsChecked = [bool]$Package.selected
  $check.Tag = $Package.id
  $check.VerticalAlignment = 'Center'
  $check.Margin = New-UiThickness 8, 0, 0, 0
  $check.Width = 16
  $check.Height = 16
  [System.Windows.Controls.DockPanel]::SetDock($check, 'Right')
  $itemLayout.Children.Add($check) | Out-Null

  $textStack = New-Object System.Windows.Controls.StackPanel

  $title = New-Object System.Windows.Controls.TextBlock
  $title.Text = $Package.name
  $title.FontWeight = 'SemiBold'
  $title.Foreground = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('TextPrimaryBrush') } else { New-UiBrush '#1A1A1A' }
  $title.TextWrapping = 'Wrap'

  $packageDescription = New-Object System.Windows.Controls.TextBlock
  $packageDescription.Text = $Package.description
  $packageDescription.Foreground = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('TextSecondaryBrush') } else { New-UiBrush '#5D5D5D' }
  $packageDescription.TextWrapping = 'Wrap'
  $packageDescription.Margin = New-UiThickness 0, 4, 0, 0
  $packageDescription.FontSize = 12

  $status = New-Object System.Windows.Controls.TextBlock
  $status.Text = 'Checking...'
  $status.Foreground = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('TextTertiaryBrush') } else { New-UiBrush '#8A8A8A' }
  $status.Margin = New-UiThickness 0, 8, 0, 0
  $status.FontSize = 12

  $textStack.Children.Add($title) | Out-Null
  $textStack.Children.Add($packageDescription) | Out-Null
  $textStack.Children.Add($status) | Out-Null
  $itemLayout.Children.Add($textStack) | Out-Null

  $item.Child = $itemLayout

  $toggle = {
    param($sender, $eventArgs)
    if ($eventArgs.OriginalSource -is [System.Windows.Controls.CheckBox]) {
      return
    }
    $check.IsChecked = -not [bool]$check.IsChecked
  }.GetNewClosure()
  $item.Add_MouseLeftButtonUp($toggle)

  $source = 'winget'
  if ($Package.PSObject.Properties.Name -contains 'source' -and -not [string]::IsNullOrWhiteSpace([string]$Package.source)) {
    $source = [string]$Package.source
  }

  $PackageChecks[$Package.id] = [pscustomobject]@{
    CheckBox    = $check
    Card        = $item
    Status      = $status
    Name        = $Package.name
    Description = $Package.description
    GroupId     = $GroupId
    Source      = $source
  }

  return $item
}

function New-GroupCard {
  param(
    [Parameter(Mandatory = $true)]$Group,
    [Parameter(Mandatory = $true)]$PackageChecks
  )

  $section = New-Object System.Windows.Controls.StackPanel
  $section.Margin = New-UiThickness 0, 0, 0, 18
  $section.Tag = $Group.id

  $header = New-Object System.Windows.Controls.TextBlock
  $header.Text = $Group.name
  $header.FontSize = 18
  $header.FontWeight = 'SemiBold'
  $header.Foreground = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('TextPrimaryBrush') } else { New-UiBrush '#1A1A1A' }
  $header.Margin = New-UiThickness 0, 0, 0, 4
  $section.Children.Add($header) | Out-Null

  $description = New-Object System.Windows.Controls.TextBlock
  $description.Text = $Group.description
  $description.Foreground = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('TextSecondaryBrush') } else { New-UiBrush '#5D5D5D' }
  $description.Margin = New-UiThickness 0, 0, 0, 12
  $description.TextWrapping = 'Wrap'
  $section.Children.Add($description) | Out-Null

  $items = New-Object System.Windows.Controls.WrapPanel
  foreach ($package in $Group.packages) {
    $card = New-PackageCard -Package $package -PackageChecks $PackageChecks -GroupId $Group.id
    $items.Children.Add($card) | Out-Null
  }

  $section.Children.Add($items) | Out-Null
  return $section
}

function New-OptionCard {
  param(
    [Parameter(Mandatory = $true)]$Option
  )

  $card = New-Object System.Windows.Controls.Border
  $card.Background = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('CardBrush') } else { New-UiBrush '#FFFFFF' }
  $card.BorderBrush = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('CardStrokeBrush') } else { New-UiBrush '#E5E5E5' }
  $card.BorderThickness = New-UiThickness 1
  $card.CornerRadius = New-Object System.Windows.CornerRadius 8
  $card.Background = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('CardBrush') } else { New-UiBrush '#FFFFFF' }
  $card.BorderBrush = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('CardStrokeBrush') } else { New-UiBrush '#E5E5E5' }
  $card.Padding = New-UiThickness 16
  $card.Margin = New-UiThickness 0, 0, 0, 12
  $card.Cursor = [System.Windows.Input.Cursors]::Hand

  $layout = New-Object System.Windows.Controls.DockPanel

  $check = New-Object System.Windows.Controls.CheckBox
  $check.IsChecked = [bool]$Option.selected
  $check.Tag = $Option.id
  $check.VerticalAlignment = 'Center'
  $check.Margin = New-UiThickness 12, 0, 0, 0
  $check.Width = 16
  $check.Height = 16
  [System.Windows.Controls.DockPanel]::SetDock($check, 'Right')
  $layout.Children.Add($check) | Out-Null

  $textStack = New-Object System.Windows.Controls.StackPanel

  $title = New-Object System.Windows.Controls.TextBlock
  $title.Text = $Option.name
  $title.FontWeight = 'SemiBold'
  $title.Foreground = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('TextPrimaryBrush') } else { New-UiBrush '#1A1A1A' }

  $description = New-Object System.Windows.Controls.TextBlock
  $description.Text = $Option.description
  $description.Foreground = if ($script:ThemeWindow) { $script:ThemeWindow.FindResource('TextSecondaryBrush') } else { New-UiBrush '#5D5D5D' }
  $description.TextWrapping = 'Wrap'
  $description.Margin = New-UiThickness 0, 4, 0, 0

  $textStack.Children.Add($title) | Out-Null
  $textStack.Children.Add($description) | Out-Null

  # Optional text fields, shown while the option is checked.
  $fieldBoxes = @{}
  if ($Option.PSObject.Properties['fields'] -and $Option.fields) {
    $fieldsPanel = New-Object System.Windows.Controls.StackPanel
    $fieldsPanel.Margin = New-UiThickness 0, 4, 0, 0
    $fieldsPanel.Cursor = [System.Windows.Input.Cursors]::Arrow
    foreach ($field in $Option.fields) {
      $label = New-Object System.Windows.Controls.TextBlock
      $label.Text = $field.label
      $label.Margin = New-UiThickness 0, 8, 0, 4
      $label.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'TextSecondaryBrush')

      $box = New-Object System.Windows.Controls.TextBox
      $box.Tag = $field.id
      $value = ''
      if ($field.PSObject.Properties['prefill'] -and $field.prefill -eq 'computerName') {
        $value = [System.Net.Dns]::GetHostName()
      }
      if (-not $value -and $field.PSObject.Properties['default']) {
        $value = [string]$field.default
      }
      $box.Text = $value

      $fieldsPanel.Children.Add($label) | Out-Null
      $fieldsPanel.Children.Add($box) | Out-Null
      $fieldBoxes[[string]$field.id] = $box
    }
    $fieldsPanel.Visibility = if ($check.IsChecked -eq $true) { 'Visible' } else { 'Collapsed' }
    # Clicks inside the fields must not toggle the card.
    $fieldsPanel.Add_MouseLeftButtonUp({ param($sender, $eventArgs) $eventArgs.Handled = $true })
    $textStack.Children.Add($fieldsPanel) | Out-Null

    $showFields = {
      $fieldsPanel.Visibility = if ($check.IsChecked -eq $true) { 'Visible' } else { 'Collapsed' }
    }.GetNewClosure()
    $check.Add_Checked($showFields)
    $check.Add_Unchecked($showFields)
  }

  $layout.Children.Add($textStack) | Out-Null
  $card.Child = $layout

  $toggle = {
    param($sender, $eventArgs)
    if ($eventArgs.OriginalSource -is [System.Windows.Controls.CheckBox]) {
      return
    }
    $check.IsChecked = -not [bool]$check.IsChecked
  }.GetNewClosure()
  $card.Add_MouseLeftButtonUp($toggle)

  return [pscustomobject]@{
    Card     = $card
    CheckBox = $check
    Fields   = $fieldBoxes
  }
}

function Update-SelectionSummary {
  param(
    [Parameter(Mandatory = $true)]$Window,
    [Parameter(Mandatory = $true)]$PackageChecks
  )

  $selected = @($PackageChecks.Values | Where-Object { $_.CheckBox.IsChecked -eq $true })
  $summary = $Window.FindName('SelectionSummaryText')
  $summary.Text = "$($selected.Count) package(s) selected"
}

function Set-VisiblePackages {
  param(
    [Parameter(Mandatory = $true)]$PackageChecks,
    [Parameter(Mandatory = $true)]$GroupCards,
    [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Query,
    [Parameter(Mandatory = $true)][AllowEmptyString()][string]$ActiveGroupId
  )

  $normalized = $Query.Trim().ToLowerInvariant()
  $searching = -not [string]::IsNullOrWhiteSpace($normalized)

  foreach ($entry in $PackageChecks.Values) {
    $haystack = "$($entry.Name) $($entry.Description) $($entry.CheckBox.Tag)".ToLowerInvariant()
    $matchesQuery = -not $searching -or $haystack.Contains($normalized)
    $matchesGroup = $searching -or [string]::IsNullOrWhiteSpace($ActiveGroupId) -or $entry.GroupId -eq $ActiveGroupId
    $entry.Card.Visibility = if ($matchesQuery -and $matchesGroup) { 'Visible' } else { 'Collapsed' }
  }

  foreach ($groupId in $GroupCards.Keys) {
    $section = $GroupCards[$groupId]
    $visibleChildren = @(
      $PackageChecks.Values |
        Where-Object { $_.GroupId -eq $groupId -and $_.Card.Visibility -eq 'Visible' }
    )
    $section.Visibility = if ($visibleChildren.Count -gt 0) { 'Visible' } else { 'Collapsed' }

    $showHeader = $searching
    if ($section.Children.Count -ge 2) {
      $section.Children[0].Visibility = if ($showHeader) { 'Visible' } else { 'Collapsed' }
      $section.Children[1].Visibility = if ($showHeader) { 'Visible' } else { 'Collapsed' }
    }
  }
}

function Show-SetupPage {
  param(
    [Parameter(Mandatory = $true)]$Window,
    [Parameter(Mandatory = $true)]$NavButtons,
    [Parameter(Mandatory = $true)]$Catalog,
    [Parameter(Mandatory = $true)][string]$PageId
  )

  $homeView = $Window.FindName('HomeView')
  $catalogView = $Window.FindName('CatalogView')
  $extrasView = $Window.FindName('ExtrasView')
  $pageTitle = $Window.FindName('PageTitleText')
  $pageDescription = $Window.FindName('PageDescriptionText')
  $pageEyebrow = $Window.FindName('PageEyebrowText')
  $selectAllButton = $Window.FindName('SelectAllButton')
  $selectNoneButton = $Window.FindName('SelectNoneButton')
  $showCatalogActions = $PageId -ne 'home' -and $PageId -ne 'extras'
  $selectAllButton.Visibility = if ($showCatalogActions) { 'Visible' } else { 'Collapsed' }
  $selectNoneButton.Visibility = if ($showCatalogActions) { 'Visible' } else { 'Collapsed' }

  $script:ThemePageId = $PageId
  foreach ($button in $NavButtons.Values) {
    Set-NavButtonState -Button $button -Selected ($button.Tag -eq $PageId)
  }

  $homeView.Visibility = 'Collapsed'
  $catalogView.Visibility = 'Collapsed'
  $extrasView.Visibility = 'Collapsed'

  if ($PageId -eq 'home') {
    $homeView.Visibility = 'Visible'
    return
  }

  if ($PageId -eq 'extras') {
    $extrasView.Visibility = 'Visible'
    return
  }

  $group = @($Catalog.groups | Where-Object { $_.id -eq $PageId }) | Select-Object -First 1
  if ($group) {
    $pageEyebrow.Text = 'Apps'
    $pageTitle.Text = $group.name
    $pageDescription.Text = $group.description
  } else {
    $pageEyebrow.Text = 'Search'
    $pageTitle.Text = 'Results'
    $pageDescription.Text = 'Matching packages from the full catalog.'
  }

  $catalogView.Visibility = 'Visible'
}

function Add-LogLine {
  param(
    [Parameter(Mandatory = $true)]$LogList,
    [Parameter(Mandatory = $true)][string]$Message
  )

  $LogList.Items.Add($Message) | Out-Null
  $LogList.ScrollIntoView($LogList.Items[$LogList.Items.Count - 1])
}

function New-SetupWindow {
  param(
    [Parameter(Mandatory = $true)]$Catalog
  )

  Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml

  $xamlPath = Get-UiXamlPath
  if (-not (Test-Path -LiteralPath $xamlPath)) {
    throw "UI markup not found at $xamlPath."
  }

  [xml]$xaml = Get-Content -LiteralPath $xamlPath -Raw -Encoding UTF8
  $reader = New-Object System.Xml.XmlNodeReader $xaml
  $window = [Windows.Markup.XamlReader]::Load($reader)
  $script:ThemeWindow = $window
  $script:ThemePreference = 'system'
  $script:ThemePageId = 'home'
  $script:ThemeNavButtons = @{}
  $script:ThemePackageChecks = @{}
  $script:ThemeGroupCards = @{}
  $script:ThemeCategoryTiles = @{}
  Apply-SetupTheme -Window $window -Preference 'system'

  $navPanel = $window.FindName('NavPanel')
  $groupsPanel = $window.FindName('GroupsPanel')
  $optionsPanel = $window.FindName('OptionsPanel')
  $homeCategoriesPanel = $window.FindName('HomeCategoriesPanel')
  $packageChecks = @{}
  $optionChecks = @{}
  $optionFields = @{}
  $navButtons = @{}
  $groupCards = @{}
  $categoryTiles = @{}

  $navItems = @(
    @{ Id = 'home'; Glyph = [char]0xE80F; Label = 'Home' }
  )
  $groupGlyphs = @{
    daily = [char]0xE71D
    dev   = [char]0xE943
  }

  foreach ($group in $Catalog.groups) {
    $glyph = if ($groupGlyphs.ContainsKey([string]$group.id)) {
      $groupGlyphs[[string]$group.id]
    } else {
      [char]0xE8F1
    }
    $navItems += @{
      Id    = [string]$group.id
      Glyph = $glyph
      Label = [string]$group.name
    }
  }

  $navItems += @{ Id = 'extras'; Glyph = [char]0xE713; Label = 'Extras' }

  foreach ($item in $navItems) {
    $button = New-NavButton -Window $window -Id $item.Id -Glyph ([string]$item.Glyph) -Label $item.Label
    $navPanel.Children.Add($button) | Out-Null
    $navButtons[$item.Id] = $button
  }

  $script:ThemeNavButtons = $navButtons
  $script:ThemePackageChecks = $packageChecks
  $script:ThemeGroupCards = $groupCards
  $script:ThemeCategoryTiles = $categoryTiles
  Set-NavButtonState -Button $navButtons['home'] -Selected $true

  foreach ($group in $Catalog.groups) {
    $card = New-GroupCard -Group $group -PackageChecks $packageChecks
    $groupsPanel.Children.Add($card) | Out-Null
    $groupCards[[string]$group.id] = $card

    $glyph = if ($groupGlyphs.ContainsKey([string]$group.id)) {
      $groupGlyphs[[string]$group.id]
    } else {
      [char]0xE8F1
    }
    $tile = New-HomeCategoryCard -Id ([string]$group.id) -Title ([string]$group.name) -Description ([string]$group.description) -Glyph ([string]$glyph) -Accent (Get-UiAccentForKey -Key ([string]$group.id))
    $homeCategoriesPanel.Children.Add($tile) | Out-Null
    $categoryTiles[[string]$group.id] = $tile
  }

  $extrasTile = New-HomeCategoryCard -Id 'extras' -Title 'Extras' -Description 'Windows debloat and upgrade options.' -Glyph ([string][char]0xE713) -Accent '#038387'
  $homeCategoriesPanel.Children.Add($extrasTile) | Out-Null
  $categoryTiles['extras'] = $extrasTile

  foreach ($option in $Catalog.options) {
    $optionUi = New-OptionCard -Option $option
    $optionsPanel.Children.Add($optionUi.Card) | Out-Null
    $optionChecks[$option.id] = $optionUi.CheckBox
    $optionFields[$option.id] = $optionUi.Fields

    # An option with "requires" shows only while that package is checked.
    if ($option.PSObject.Properties['requires'] -and $packageChecks.ContainsKey([string]$option.requires)) {
      $requiredCheck = $packageChecks[[string]$option.requires].CheckBox
      $dependentCard = $optionUi.Card
      $syncRequired = {
        $dependentCard.Visibility = if ($requiredCheck.IsChecked -eq $true) { 'Visible' } else { 'Collapsed' }
      }.GetNewClosure()
      $requiredCheck.Add_Checked($syncRequired)
      $requiredCheck.Add_Unchecked($syncRequired)
      & $syncRequired
    }
  }

  Update-ThemeCards

  return [pscustomobject]@{
    Window         = $window
    PackageChecks  = $packageChecks
    OptionChecks   = $optionChecks
    OptionFields   = $optionFields
    NavButtons     = $navButtons
    GroupCards     = $groupCards
    CategoryTiles  = $categoryTiles
  }
}

function Show-SetupWindow {
  param(
    [Parameter(Mandatory = $true)]$Catalog,
    [switch]$ListOnly
  )

  $ui = New-SetupWindow -Catalog $Catalog
  $window = $ui.Window
  $packageChecks = $ui.PackageChecks
  $optionChecks = $ui.OptionChecks
  $optionFields = $ui.OptionFields
  $navButtons = $ui.NavButtons
  $groupCards = $ui.GroupCards
  $categoryTiles = $ui.CategoryTiles

  # Do not use GetNewClosure() on handlers in this function: it binds them to a
  # separate module that cannot see the setup functions or $script: variables
  # unless everything runs in the global scope. This function stays on the call
  # stack while the window is open, so its variables are already visible.
  $window.Add_SourceInitialized({
      $dark = (Resolve-SetupThemeName -Preference $script:ThemePreference) -eq 'dark'
      Set-SetupWindowChrome -Window $window -Dark:$dark
    })

  if ($ListOnly) {
    Update-SelectionSummary -Window $window -PackageChecks $packageChecks
    $window.Show()
    $window.UpdateLayout()
    $selected = @($packageChecks.Values | Where-Object { $_.CheckBox.IsChecked -eq $true }).Count
    Write-Host ("UI_OK packages={0} selected={1}" -f $packageChecks.Count, $selected)
    $window.Close()
    return
  }

  $themeBox = $window.FindName('ThemeBox')
  $searchBox = $window.FindName('SearchBox')
  $searchPlaceholder = $window.FindName('SearchPlaceholder')
  $selectAllButton = $window.FindName('SelectAllButton')
  $selectNoneButton = $window.FindName('SelectNoneButton')
  $installButton = $window.FindName('InstallButton')
  $closeButton = $window.FindName('CloseButton')
  $selectionView = $window.FindName('SelectionView')
  $progressView = $window.FindName('ProgressView')
  $progressTitle = $window.FindName('ProgressTitle')
  $progressBar = $window.FindName('InstallProgress')
  $logList = $window.FindName('LogList')
  $wingetStatusText = $window.FindName('WingetStatusText')
  $footerHintText = $window.FindName('FooterHintText')
  $subtitleText = $window.FindName('SubtitleText')

  $state = [hashtable]::Synchronized(@{
      Running         = $false
      Done            = $false
      Progress        = 0
      Title           = ''
      Logs            = New-Object System.Collections.ArrayList
      InstalledMap    = @{}
      ScanDone        = $false
      WingetAvailable = $false
      ErrorMessage    = $null
      RestartRequired = $false
      PageId          = 'home'
    })

  $refreshSummary = {
    Update-SelectionSummary -Window $window -PackageChecks $packageChecks
  }

  $refreshCatalog = {
    Set-VisiblePackages -PackageChecks $packageChecks -GroupCards $groupCards -Query $searchBox.Text -ActiveGroupId $state.PageId
  }

  $goToPage = {
    param([string]$PageId)
    $state.PageId = $PageId
    Show-SetupPage -Window $window -NavButtons $navButtons -Catalog $Catalog -PageId $PageId
    & $refreshCatalog
  }

  foreach ($entry in $packageChecks.Values) {
    $entry.CheckBox.Add_Checked($refreshSummary)
    $entry.CheckBox.Add_Unchecked($refreshSummary)
  }

  foreach ($button in $navButtons.Values) {
    $button.Add_Click({
        param($sender, $eventArgs)
        if (-not [string]::IsNullOrWhiteSpace($searchBox.Text)) {
          $searchBox.Text = ''
        }
        & $goToPage ([string]$sender.Tag)
      })
  }

  foreach ($tile in $categoryTiles.Values) {
    $tile.Add_MouseLeftButtonUp({
        param($sender, $eventArgs)
        & $goToPage ([string]$sender.Tag)
      })
  }

  $searchBox.Add_TextChanged({
      $query = $searchBox.Text
      $searchPlaceholder.Visibility = if ([string]::IsNullOrWhiteSpace($query)) { 'Visible' } else { 'Collapsed' }

      if (-not [string]::IsNullOrWhiteSpace($query)) {
        $state.PageId = 'search'
        Show-SetupPage -Window $window -NavButtons $navButtons -Catalog $Catalog -PageId 'search'
      } elseif ($state.PageId -eq 'search') {
        $state.PageId = 'home'
        Show-SetupPage -Window $window -NavButtons $navButtons -Catalog $Catalog -PageId 'home'
      }

      & $refreshCatalog
    })

  $selectAllButton.Add_Click({
      foreach ($entry in $packageChecks.Values) {
        if ($entry.Card.Visibility -eq 'Visible') {
          $entry.CheckBox.IsChecked = $true
        }
      }
    })

  $selectNoneButton.Add_Click({
      foreach ($entry in $packageChecks.Values) {
        if ($entry.Card.Visibility -eq 'Visible') {
          $entry.CheckBox.IsChecked = $false
        }
      }
    })

  $closeButton.Add_Click({ $window.Close() })

  $installedStatusBrush = $window.FindResource('SuccessBrush')
  $missingStatusBrush = $window.FindResource('TextTertiaryBrush')
  $wingetMissingBrush = $window.FindResource('DangerBrush')

  $themeBox.Add_SelectionChanged({
      $selected = $themeBox.SelectedItem
      if ($selected -and $selected.Tag) {
        Apply-SetupTheme -Window $window -Preference ([string]$selected.Tag)
      }
    })

  $themeChangedHandler = [Microsoft.Win32.UserPreferenceChangedEventHandler]{
    param($sender, $eventArgs)
    if ($eventArgs.Category -ne [Microsoft.Win32.UserPreferenceCategory]::General) {
      return
    }
    if ($script:ThemePreference -ne 'system') {
      return
    }
    $null = $window.Dispatcher.BeginInvoke([action]{
        if ($script:ThemePreference -eq 'system') {
          Apply-SetupTheme -Window $window -Preference 'system'
        }
      })
  }
  [Microsoft.Win32.SystemEvents]::add_UserPreferenceChanged($themeChangedHandler)

  $applyScanResults = {
    foreach ($entry in $packageChecks.Values) {
      $packageId = [string]$entry.CheckBox.Tag
      if ($state.InstalledMap.ContainsKey($packageId) -and $state.InstalledMap[$packageId]) {
        $entry.Status.Text = 'Already installed'
        $entry.Status.Foreground = $installedStatusBrush
      } else {
        $entry.Status.Text = 'Not installed'
        $entry.Status.Foreground = $missingStatusBrush
      }
    }
  }

  $scanTimer = New-Object System.Windows.Threading.DispatcherTimer
  $scanTimer.Interval = [TimeSpan]::FromMilliseconds(250)
  $scanTimer.Add_Tick({
      if ($state.WingetAvailable) {
        $wingetStatusText.Text = 'Available'
        $wingetStatusText.Foreground = $installedStatusBrush
      } elseif ($state.ScanDone) {
        $wingetStatusText.Text = 'Not found'
        $wingetStatusText.Foreground = $wingetMissingBrush
        $installButton.IsEnabled = $false
        $footerHintText.Text = 'Install App Installer from the Microsoft Store to use winget.'
      }

      if ($state.ScanDone) {
        & $applyScanResults
        $scanTimer.Stop()
        if (-not $state.Running) {
          $footerHintText.Text = 'Review the selection and click Install selected.'
        }
      }
    })

  $progressTimer = New-Object System.Windows.Threading.DispatcherTimer
  $progressTimer.Interval = [TimeSpan]::FromMilliseconds(200)
  $progressTimer.Add_Tick({
      $progressBar.Value = [double]$state.Progress
      if ($state.Title) {
        $progressTitle.Text = $state.Title
      }

      while ($state.Logs.Count -gt $logList.Items.Count) {
        Add-LogLine -LogList $logList -Message ([string]$state.Logs[$logList.Items.Count])
      }

      if ($state.Done) {
        $progressTimer.Stop()
        $installButton.Content = 'Restart now'
        $installButton.IsEnabled = $true
        $closeButton.Content = 'Restart later'
        if ($state.RestartRequired) {
          $subtitleText.Text = 'Installation finished. Some changes apply only after a restart.'
        } else {
          $subtitleText.Text = 'Installation finished. Restart now or later.'
        }
        $hint = if ($state.ErrorMessage) { $state.ErrorMessage } else { 'Everything selected was processed.' }
        $footerHintText.Text = "$hint Save your work in other apps before restarting."
      }
    })

  $installButton.Add_Click({
      if ($state.Running) {
        return
      }
      # After a run this button is "Restart now".
      if ($state.Done) {
        $installButton.IsEnabled = $false
        $footerHintText.Text = 'Restarting...'
        Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\shutdown.exe') -ArgumentList @('/r', '/t', '0') -WindowStyle Hidden
        return
      }

      $selectedPackages = @(
        $packageChecks.Values |
          Where-Object { $_.CheckBox.IsChecked -eq $true } |
          ForEach-Object {
            [pscustomobject]@{
              Id     = [string]$_.CheckBox.Tag
              Name   = $_.Name
              Source = $_.Source
            }
          }
      )

      $runDebloat = $false
      $upgradeInstalled = $false
      if ($optionChecks.ContainsKey('debloat')) {
        $runDebloat = $optionChecks['debloat'].IsChecked -eq $true
      }
      if ($optionChecks.ContainsKey('upgradeInstalled')) {
        $upgradeInstalled = $optionChecks['upgradeInstalled'].IsChecked -eq $true
      }
      $enableDeveloperMode = $false
      if ($optionChecks.ContainsKey('developerMode')) {
        $enableDeveloperMode = $optionChecks['developerMode'].IsChecked -eq $true
      }
      $installCursor = $false
      if ($optionChecks.ContainsKey('cursor')) {
        $installCursor = $optionChecks['cursor'].IsChecked -eq $true
      }
      $gitConfig = $null
      # The card is hidden while Git is not checked; a hidden option does not run.
      if ($optionChecks.ContainsKey('gitConfig') -and $optionChecks['gitConfig'].IsChecked -eq $true -and
        $optionChecks['gitConfig'].Parent.Parent.Visibility -eq 'Visible') {
        $gitFields = $optionFields['gitConfig']
        $gitName = $gitFields['name'].Text.Trim()
        $gitEmail = $gitFields['email'].Text.Trim()
        $gitBranch = $gitFields['branch'].Text.Trim()
        $gitProblem = $null
        $gitFocus = $null
        if (-not $gitName -or $gitName.Contains('"')) {
          $gitProblem = 'Git config is on in Extras: type your name (without double quotes), or turn the option off.'
          $gitFocus = $gitFields['name']
        } elseif ($gitEmail -notmatch '^[^@\s"]+@[^@\s"]+\.[^@\s"]+$') {
          $gitProblem = 'Git config is on in Extras: type a valid email, or turn the option off.'
          $gitFocus = $gitFields['email']
        } elseif ($gitBranch -notmatch '^(?!-)(?!.*\.\.)(?!.*//)[A-Za-z0-9._/-]+(?<![./])$') {
          $gitProblem = 'Type a valid default branch name for Git, such as main.'
          $gitFocus = $gitFields['branch']
        }
        if ($gitProblem) {
          [System.Windows.MessageBox]::Show($gitProblem, 'Git config', 'OK', 'Information') | Out-Null
          & $goToPage 'extras'
          [void]$gitFocus.Focus()
          return
        }
        $gitConfig = @{ Name = $gitName; Email = $gitEmail; Branch = $gitBranch }
      }
      $newComputerName = ''
      if ($optionChecks.ContainsKey('computerName') -and $optionChecks['computerName'].IsChecked -eq $true) {
        $nameBox = $optionFields['computerName']['name']
        $typedName = $nameBox.Text.Trim()
        if ($typedName -notmatch '^(?=.{1,15}$)(?![0-9]+$)(?!-)[A-Za-z0-9-]+(?<!-)$') {
          [System.Windows.MessageBox]::Show(
            'Type a computer name with up to 15 letters, digits, or hyphens (not only digits, and no hyphen at the start or end), or turn the option off.',
            'Computer name', 'OK', 'Information') | Out-Null
          & $goToPage 'extras'
          [void]$nameBox.Focus()
          return
        }
        if ($typedName -cne [System.Net.Dns]::GetHostName()) {
          $newComputerName = $typedName
        }
      }

      if ($selectedPackages.Count -eq 0 -and -not $runDebloat -and -not $enableDeveloperMode -and -not $installCursor -and -not $gitConfig -and -not $newComputerName) {
        [System.Windows.MessageBox]::Show(
          'Select at least one package or an extra option to continue.',
          'Nothing selected',
          'OK',
          'Information'
        ) | Out-Null
        return
      }

      $state.Running = $true
      $state.RestartRequired = $false
      $state.Done = $false
      $state.Progress = 0
      $state.Title = 'Preparing installation...'
      $state.ErrorMessage = $null
      $state.Logs.Clear()
      $logList.Items.Clear()

      $selectionView.Visibility = 'Collapsed'
      $progressView.Visibility = 'Visible'
      $installButton.IsEnabled = $false
      $selectAllButton.IsEnabled = $false
      $selectNoneButton.IsEnabled = $false
      $searchBox.IsEnabled = $false
      $subtitleText.Text = 'Follow the progress below. Keep this window open until it finishes.'
      $footerHintText.Text = 'Do not close PowerShell while the installation is running.'

      Start-InstallWorker -State $state -Packages $selectedPackages -RunDebloat $runDebloat -UpgradeInstalled $upgradeInstalled -EnableDeveloperMode $enableDeveloperMode -InstallCursor $installCursor -GitConfig $gitConfig -NewComputerName $newComputerName
      $progressTimer.Start()
    })

  $window.Add_Closed({
      [Microsoft.Win32.SystemEvents]::remove_UserPreferenceChanged($themeChangedHandler)
      $scanTimer.Stop()
      $progressTimer.Stop()
      if ($null -ne $script:InstallWorker) {
        $script:InstallWorker.Dispose()
      }
      if ($null -ne $script:InstallRunspace) {
        $script:InstallRunspace.Close()
        $script:InstallRunspace.Dispose()
      }
    })

  Update-SelectionSummary -Window $window -PackageChecks $packageChecks
  $scanTimer.Start()
  Start-PackageScan -State $state -Catalog $Catalog

  # ShowDialog instead of Application.Run: when Application.Run ends it shuts
  # down this thread's dispatcher, and every later run in the same PowerShell
  # session then fails while loading the XAML.
  $window.ShowDialog() | Out-Null

  if ($null -ne $script:ScanWorker) {
    $script:ScanWorker.Dispose()
  }
  if ($null -ne $script:ScanRunspace) {
    $script:ScanRunspace.Close()
    $script:ScanRunspace.Dispose()
  }
}
