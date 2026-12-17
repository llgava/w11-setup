# Windows 11 Setup

Personal setup to get a freshly formatted Windows 11 machine ready, with a WPF window to select or clear what gets installed.

## What the script does

- Opens a WPF window with packages grouped by category
- Lets you search, select all, or clear all
- Detects packages that are already installed
- Installs the selected apps with `winget`
- Can upgrade apps that are already installed
- Can run a Windows debloat

The app catalog lives in [`catalog.json`](catalog.json). Edit that file to add or remove a package. Each package can include an `iconUrl` pointing to a square PNG.

## Project layout

- `install.ps1`: entry point. Finds or downloads the other files and opens the window.
- `catalog.json`: package list and default selection.
- `scripts/bootstrap.ps1`: STA relaunch and catalog loading.
- `scripts/winget.ps1`: winget checks and install commands.
- `scripts/ui.ps1`: WPF window logic.
- `scripts/ui.xaml`: WPF layout.
- `scripts/setup.ps1`: background scan, installation, and optional debloat.

## How to run

From the repository folder:

```powershell
powershell -STA -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

After the script is on the `main` branch, you can also download and open it directly:

```powershell
irm "https://raw.githubusercontent.com/llgava/w11-setup/refs/heads/main/install.ps1" | iex
```

When launched from GitHub, `install.ps1` downloads the other setup files before opening the window.

## Requirements

- Windows 11
- PowerShell 5.1 or later
- `winget` available on PATH
- Internet connection

---

> Check out my Minecraft development team: [Seface Studios](https://github.com/Seface-Studios)
