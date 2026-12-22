# Awake#

Small Windows tray utility that toggles **lid close on battery** between:

- **Do nothing** (Καμία ενέργεια)
- **Hibernate** (Αδρανοποίηση)

It is **not** Microsoft PowerToys Awake and does **not** keep the PC awake.

## Install (recommended)

1. Download **`AwakeHash-Setup.exe`** from the [latest release](https://github.com/sun74/awake-hash/releases/latest).
2. Run it and choose whether it should start with Windows.

## Manual install

1. Copy the repo files to a folder (or run from a clone).
2. Run `Install.bat`.

Installed files live in: `%LOCALAPPDATA%\LidToggle\`

## Usage

| Action | Result |
|--------|--------|
| Left-click tray icon | Toggle Do nothing ↔ Hibernate |
| Right-click tray | Pick action, **Start with Windows**, **Έλεγχος για ενημέρωση** (check for updates), Exit |
| `Ctrl+Alt+L` | One-shot toggle (after install) |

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

## Privacy / safety

- No telemetry and no background downloads
- The only network access is the version check described above (once at startup and on demand from
  the tray menu): a plain HTTPS request to GitHub that carries no personal data
- Changes only the **DC (on battery) lid close** power setting via `powercfg`
- Does not unlock or change other PowerToys settings

## License

MIT
