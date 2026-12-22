# Awake#

Small Windows tray utility that toggles **lid close on battery** between:

- **Do nothing** (Καμία ενέργεια)
- **Hibernate** (Αδρανοποίηση)
- **Shutdown** (Τερματισμός) — selectable from the tray menu

It is **not** Microsoft PowerToys Awake and does **not** keep the PC awake.

## Install (recommended)

1. Download **`AwakeHash-Setup.exe`** from the [latest release](https://github.com/sun74/awake-hash/releases/latest).
2. Run it and choose whether it should start with Windows.

## Manual install

1. Copy the repo files to a folder (or run from a clone).
2. Run `Install.bat`.

Installed files live in: `%LOCALAPPDATA%\LidToggle\`

## Uninstall

1. Run `Uninstall.bat` from the install folder (`%LOCALAPPDATA%\LidToggle\`) — or `Uninstall.ps1` from the repo.
2. Confirm. The app closes and the following are removed:
   - the tray process
   - the Desktop / Start menu / Startup shortcuts (including the `Ctrl+Alt+L` hotkey)
   - the install folder (code + `settings.json`)

The **lid close on battery** power setting returns to your power plan's default. Options: `-DryRun`
(reports what would happen, changes nothing), `-Force` (no dialogs, for scripted use).

## Usage

| Action | Result |
|--------|--------|
| Left-click tray icon | Open the menu (same as right-click) |
| Right-click tray | Pick action (Do nothing / Hibernate / **Shutdown**), **Start with Windows**, **Έλεγχος για ενημέρωση** (check for updates), Exit |
| `Ctrl+Alt+L` | One-shot toggle Do nothing ↔ Hibernate (after install) |
| `Ρυθμίσεις...` (menu) | Battery protection: enable, battery % threshold, countdown minutes |

The tray menu shows the running version at the bottom (**Έκδοση v…**), and the icon tooltip carries it too.

When a newer release exists, the menu shows **Νέα έκδοση v… — Λήψη...** which opens the download page.

## Requirements

- Windows 10/11 (laptop with lid power options)
- Hibernate available on the device

## Version check

At startup (and on demand via **Έλεγχος για ενημέρωση** in the tray menu) Awake# asks GitHub for the
latest release of `sun74/awake-hash` and compares it with its own version
(`$script:AwakeHashVersion` in `LidToggle.Lib.ps1`). If GitHub is unreachable it falls back to the
[`VERSION`](VERSION) file in the repo. When a newer release exists, a notification is shown once per
version and the tray menu gets a **Νέα έκδοση** entry linking to the download page.

### Releasing a new version

1. Bump `$script:AwakeHashVersion` in `LidToggle.Lib.ps1` (e.g. `1.2.0`).
2. Set the `VERSION` file to the same number.
3. Tag `v1.2.0` and publish a GitHub release with `AwakeHash-Setup.exe`.

## Battery protection

When **Ρυθμίσεις... → Προστασία μπαταρίας** is enabled (default) and the laptop runs on battery
with the lid closed, Awake# watches the battery level. Below your threshold (default **10%**) a
**countdown window** opens (default **2 minutes**, adjustable in settings):

- **Τερματισμός** — shut down immediately
- **Άκυρο** — dismiss; the prompt returns on the next 5-point battery drop (or after AC is
  restored and the battery falls below the threshold again)
- If nothing is pressed, the PC shuts down when the countdown ends

The threshold, countdown time and on/off switch live in **Ρυθμίσεις...** and are stored in
`%LOCALAPPDATA%\LidToggle\settings.json`.

## Privacy / safety

- No telemetry and no background downloads
- The only network access is the version check described above (once at startup and on demand from
  the tray menu): a plain HTTPS request to GitHub that carries no personal data
- Changes only the **DC (on battery) lid close** power setting via `powercfg`
- Battery protection can shut down the PC (lid closed, on battery, below your threshold) — but
  always after a visible countdown that you can cancel
- Does not unlock or change other PowerToys settings

## License

MIT
