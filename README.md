# Windows 11 Setup

Personal setup to get a freshly formatted Windows 11 machine ready, with a WPF window to select or clear what gets installed.

## What the script does

- Opens a WPF window with packages grouped by category
- Lets you search, select all, or clear all
- Detects packages that are already installed
- Installs the selected apps with `winget`
- Can upgrade apps that are already installed
- Sets up the Starship prompt when Starship is selected (see below)
- Sets up Windows Terminal when Windows Terminal or Starship is selected (see below)
- Sets up WSL2 with the latest Ubuntu LTS when Docker Desktop is selected (see below)
- Can turn on Windows Developer Mode (Extras, off by default; asks for administrator permission)
- Can install the W11 Cursor Dark mouse pointers by Jepri Creations (Extras, off by default). The files are in `assets/cursors/w11-dark`; they go to `%LOCALAPPDATA%\Cursors` and apply to the current user only, without administrator permission
- Can set your global Git config (Extras, shown and on by default only while Git is selected): you type the name and email (both required) and the default branch (`main` by default), and it also sets `core.autocrlf true`
- Can rename the computer (Extras, off by default): the field starts with the current name. Asks for administrator permission and applies after a restart. The user folder under `C:\Users` keeps its name
- When it finishes, offers **Restart now** or **Restart later**
- Can run a Windows debloat

### Starship setup

When Starship is in the selection, the setup also:

- installs JetBrainsMono Nerd Font (`DEVCOM.JetBrainsMonoNerdFont`)
- loads Starship in the PowerShell 7 and Windows PowerShell profiles
- creates `~\.config\starship.toml` from the `nerd-font-symbols` preset, without the blank line before each prompt (`add_newline = false`)

It keeps a profile that already loads Starship and an existing `starship.toml`.

### WSL2 setup

When Docker Desktop is in the selection, the setup runs this before the packages:

- installs WSL2 with `wsl --install --no-distribution` if it is missing (asks for administrator permission)
- installs the newest `Ubuntu-YY.04` from `wsl --list --online` (falls back to `Ubuntu`), unless an Ubuntu distribution is already there
- if Windows needs a restart first, adds a one-time sign-in entry that finishes the Ubuntu install after the restart
- leaves creating the Linux user to you: open Ubuntu from the Start menu the first time

### Windows Terminal setup

When Windows Terminal or Starship is in the selection, the setup:

- adds the **Omni Dracula Traditional Contrast** color scheme (the terminal colors of the Omni Dracula Theme for VS Code) and makes it the default
- sets a matching window theme, so the tab row uses the same dark tones as VS Code
- opens PowerShell 7 and Windows PowerShell with `-NoLogo`, so the version banner does not show
- sets JetBrainsMono Nerd Font as the default font when Starship was set up, unless another font is already chosen

Before changing the Windows Terminal settings it saves a copy as `settings.json.bak`.

The app catalog lives in [`catalog.json`](catalog.json). Edit that file to add or remove a package. Each package can include an `iconUrl` pointing to a square PNG, and a `source` for apps outside the winget repository (for example `"source": "msstore"` for Microsoft Store apps; the default is `winget`).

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
