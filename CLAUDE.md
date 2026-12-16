# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repository Overview

This is a macOS laptop setup automation repository that installs and configures applications and system settings. The installation process is orchestrated through a main script that sequentially executes modular installation scripts.

## Architecture

### Installation Flow

The main entry point is [install.sh](install.sh), which executes scripts in this order:

1. [install_brew.sh](install_brew.sh) - Installs all Homebrew packages and cask applications in one consolidated command. Always includes Proton VPN (pinned) and Proton Pass.
   - [install_cf.sh](install_cf.sh) - Installs the Cloudflare CLI `cf` via npm (needs node from the brew step)
   - [install_container.sh](install_container.sh) - Starts Apple `container` as a login service (`brew services`), sets Orchard (GUI) to launch at login, and installs `mlx-lm` via `uv tool install` (Orchard looks for `~/.local/bin/mlx_lm.server`)
   - [install_rmc.sh](install_rmc.sh) - Installs `rmc` (reMarkable `.rm` page converter) via `uv tool install`; `-t pdf` needs Inkscape (the `inkscape` cask in install_brew.sh), `-t svg` does not
2. [install_mas.sh](install_mas.sh) - Installs Mac App Store applications (incl. ShellFish, whose iCloud Sync must be switched on by hand: its settings live in a protected container)
   - [install_talat.sh](install_talat.sh) - Installs talat from the official DMG (https://talat.app/download/mac); not on Homebrew or the App Store, Apple Silicon only
3. Configuration scripts for specific applications:
   - [install_hotcorners.sh](install_hotcorners.sh)
   - [install_swiftbar.sh](install_swiftbar.sh) - Points SwiftBar at the plugin folder `~/.config/swiftbar` (menu bar scripts, e.g. the secretary-server status plugin from the secretary repo), launches it at login
   - [install_hyperkey.sh](install_hyperkey.sh)
   - [install_rectangle.sh](install_rectangle.sh)
   - [install_linearmouse.sh](install_linearmouse.sh)

Note: [install_dock.sh](install_dock.sh) exists but is not currently invoked by the main script.

### Script Types

1. **Package Installation Scripts**: Use `brew install` or `mas install` to install applications
2. **Configuration Scripts**: Use `defaults write` to configure application preferences via macOS defaults system
3. **Application Control**: Scripts use `killall` and `open -a` to restart applications after configuration

### Configuration Pattern

Application configuration scripts follow this pattern:
- Write preferences using `defaults write com.app.bundle preference -type value`
- Restart the application to apply changes: `killall AppName && open -a AppName`
- Key modifier flag `1835008` represents the Hyperkey (Caps Lock remapped via Hyperkey app)
- Key modifier flag `1966080` represents Hyperkey + Shift

### Finder Quick Actions and `bin/`

[install_quickactions.sh](install_quickactions.sh) generates Automator Quick Actions in `~/Library/Services` (`install_quick_action_service "Name" "$SCRIPT" ["uti ..."]`; the optional UTIs limit which files it shows for):
- **Archive**: dates a file and moves it into the iCloud Drive Archive year folder.
- **Send to reMarkable** (PDF/EPUB only): runs [bin/send-to-remarkable](bin/send-to-remarkable) `--choose`, which finds the tablet (USB, last working address, mDNS `imx8mm-ferrari.local`), asks for a folder, and uploads through the tablet's web interface over an SSH tunnel, so no metadata writing or UI restart is needed. Needs root SSH key auth to the tablet via `~/.ssh/config`. EPUBs get the book's own title and take about a minute to convert on the tablet. `send-to-remarkable --help` for CLI use.
- **Get from reMarkable** (on a folder): runs [bin/get-from-remarkable](bin/get-from-remarkable) `--choose --reveal --output <folder>`, which lists the tablet's documents (most recently changed first, multi-select) and saves them into that folder as PDFs that the tablet renders itself through its web interface (`/download/<uuid>/pdf`, with `/placeholder` as a fallback for older firmware), handwriting and highlights included. It needs no upload lock because it does not change the web interface's current folder. `get-from-remarkable --help` for CLI use.

Both scripts share [lib/remarkable.sh](lib/remarkable.sh): tablet discovery and the pinned host key, Finder alerts and notifications, metadata parsing (JXA) and the web-interface tunnel.

[remarkable/rm-import](remarkable/rm-import) is the tablet-side counterpart (BusyBox sh, runs ON the tablet) for an iPhone share-sheet shortcut with Secure ShellFish: the shortcut creates a batch directory (`rm-import --new-batch`), uploads into it, and runs `rm-import --batch DIR b64:<folder>`. It selects the folder with `wget` and uploads with a hand-written HTTP request over `nc` (the web interface rejects BusyBox wget's uploads with HTTP 400). The shortcut steps are in its header. [remarkable/rm-lock](remarkable/rm-lock) is the upload lock both sides share (a lease in `/tmp/rm-upload.lock` on the tablet, renewed every 15 s, abandoned after 60 s), because the web interface's "current folder" is global; the Mac pipes it to the tablet's `sh`. [remarkable/rm-export](remarkable/rm-export) is the reverse, for an iPhone download shortcut: `rm-export --list` (documents, newest first), `rm-export --get b64:<doc>` renders it to a PDF in `/home/root/outbox/o.*/` through the web interface and prints the path for ShellFish's Download action, `rm-export --done <path>` removes it. Shortcut steps are in its header. The tablet renders these PDFs in a temp folder xochitl makes once at startup (`/tmp/xochitl-XXXXXX`), which the tablet's 10-day `/tmp` cleanup deletes on a long-running tablet; every PDF download then fails with HTTP 500 ("Failed to open packed file"). [remarkable/rm-tmpfix](remarkable/rm-tmpfix) takes that folder's name from xochitl's log and makes it again; `rm-export` (beside it) and `get-from-remarkable` (piped to the tablet's `sh`) run it once on an HTTP 500 and retry. Install or update all four on the tablet with `bin/send-to-remarkable --install-tablet-import`. Tablet scripts must stick to BusyBox: e.g. `head` has no `-c` (use `dd bs=N count=1`), and there is no curl or python (wget does HTTPS).

### Shortcuts (`shortcuts/`)

[install_shortcuts.sh](install_shortcuts.sh) builds and imports the shortcuts in `shortcuts/` (skipped when already installed). Each `build-*` script writes the workflow as a plist and signs it with `shortcuts sign --mode anyone` (default output in `~/Downloads`, `--open` imports it). Action and parameter names follow the Cherri compiler's definitions (github.com/electrikmilk/cherri, `actions/*.cherri`); nested Repeat loops name their item "Repeat Item 2". Cherri itself is installed by install_brew.sh (official tap `electrikmilk/cherri`), and [install_cherri_skill.sh](install_cherri_skill.sh) clones or updates its official agent skill ([electrikmilk/cherri-skill](https://github.com/electrikmilk/cherri-skill) to `~/.claude/skills/cherri`) and the docs that skill reads (`electrikmilk/cherrilang.org` to `~/git/electrikmilk/cherrilang.org`): `cherri file.cherri` compiles and signs a shortcut, and `cherri --import=X.shortcut` decompiles one, handy for reading an existing shortcut's actions.
- **Convert to Markdown** ([shortcuts/build-convert-to-markdown](shortcuts/build-convert-to-markdown)): iOS share sheet and Finder Quick Action. Uploads each document to Reducto (`POST /upload`), parses it with r-1 mini (`POST /parse`, Markdown tables, chunking disabled), copies all of it as rich text (Make Rich Text from Markdown) to the clipboard, and saves `<name>.md` next to the original on the Mac (Run Shell Script; needs Shortcuts > Settings > Advanced > Allow Running Scripts) or opens the share sheet with the `.md` files on iOS. The Reducto API key is pasted by hand into the Text action at the top of the imported shortcut, so it lives only in Shortcuts' own sandboxed data (synced to the iPhone), never in this repo or the built file; paste it again after a re-import. Shortcuts cannot reach the iOS Keychain, and an import question kept re-asking on import. Region: `--base-url` (default EU, `https://eu.platform.reducto.ai`). Reducto supports PDF, Word, PowerPoint, email and image files; r-1 mini does not take spreadsheets.

This repo is public: keep personal data (IP addresses, document names, keys, emails) out of scripts.

### Special Configuration Files

- [linearmouse.json](linearmouse.json): JSON configuration for LinearMouse that maps mouse buttons to macOS gestures. Copied to `~/.config/linearmouse/` during installation.

### User Preferences System

The repository includes a preferences management system ([lib/preferences.sh](lib/preferences.sh)) that stores user choices persistently in `~/.config/laptop-install/preferences`. This allows scripts to ask questions once and remember the answers for future runs.

**Key functions:**
- `get_preference "key" "default"` - Retrieves a stored preference value
- `set_preference "key" "value"` - Stores a preference value
- `has_preference "key"` - Checks if a preference exists
- `ask_preference "key" "prompt" "default"` - Asks user for input only if preference not already set

**Usage example:**
```bash
source "${SCRIPT_DIR}/lib/preferences.sh"
install_proton=$(ask_preference "install_proton" "Install Proton suite? [y/N]:" "n")
```

To reset preferences and be prompted again, delete the preferences file:
```bash
rm ~/.config/laptop-install/preferences
```

## Running the Installation

Execute the main installation script:
```bash
sh install.sh
```

Run individual installation scripts:
```bash
sh install_brew.sh
sh install_rectangle.sh
# etc.
```

## Adding New Applications

1. **Homebrew packages**: Add to the `packages` array in [install_brew.sh](install_brew.sh)
2. **Homebrew casks**: Add to the `casks` array in [install_brew.sh](install_brew.sh)
3. **Mac App Store apps**: Add to the `apps` array in [install_mas.sh](install_mas.sh) with format `"<app_id> <app_name>"`

All Homebrew packages and casks are installed in a single consolidated command for efficiency.

### Prefer Official Sources

Always install from official sources. When adding a new package or cask:
- Prefer the official Homebrew core formulae (`homebrew/core`) or cask tap (`homebrew/cask`) over third-party taps.
- If a third-party tap is required, verify it is maintained by the official vendor (e.g., `hashicorp/tap/terraform` is published by HashiCorp).
- Avoid community-maintained taps or forks when an official distribution exists.
- For casks, confirm the cask points to the vendor's official download URL (`brew info --cask <name>` shows the source).
- Cloudflare's CLI (Wrangler) is installed from the official `cloudflare-wrangler` formula in `homebrew/core`, not via npm or a third-party tap.
- The new Cloudflare CLI `cf` (beta, https://developers.cloudflare.com/cf/) is installed via `npm install --global cf`, the official method (published by Cloudflare, repo `cloudflare/cf`). Do not use `brew install cf`: that is the unrelated Cloud Foundry CLI.
- Prefer `mas install` (Mac App Store) for apps that are available there, as they are sandboxed and Apple-verified.

## Adding New Configuration Scripts

1. Create a new `install_<appname>.sh` script following the existing pattern
2. Add it to [install.sh](install.sh) in the appropriate sequence
3. Use `defaults write` for preference configuration
4. Restart the app with `killall <AppName> && open -a <AppName>`

## macOS Defaults System

Configuration uses macOS `defaults` command to write preferences:
- Bundle identifiers follow pattern `com.vendor.AppName` (e.g., `com.knollsoft.Rectangle`, `com.apple.dock`)
- Use `defaults read <bundle>` to view current settings
- Use `defaults write <bundle> <key> -<type> <value>` to modify settings
- Common types: `-bool`, `-int`, `-string`, `-dict`
- Changes typically require app restart via `killall` and `open`

## Key Codes and Modifier Flags

When configuring keyboard shortcuts:
- Arrow keys: left=123, right=124, up=126, down=125
- Letters: Use keycodes (e.g., U=32, I=34, J=38, K=40)
- Modifier `1835008`: Hyperkey (all modifiers via Caps Lock)
- Modifier `1966080`: Hyperkey + Shift
