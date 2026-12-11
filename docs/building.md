# Building ArmourForge for Windows, Linux and macOS

The export presets live in `export_presets.cfg` (committed). There are three:

| Preset | Output | Notes |
| --- | --- | --- |
| Windows | `build/windows/ArmourForge.exe` | x86_64, data embedded in the .exe, icon and version info set |
| Linux | `build/linux/ArmourForge.x86_64` | x86_64, data embedded in the binary |
| macOS | `build/macos/ArmourForge.zip` | Universal (Intel + Apple Silicon) `.app` inside a zip, ad-hoc signed |

`build/` is gitignored. All three can be exported from any OS: you don't need
a Mac to make the macOS build, only to test it.

## What goes into a build

Everything under `res://` that Godot imports (bodies, hair, makeup masks,
fonts, shaders, scenes, scripts) plus `assets/characters/calibration.json`,
which the presets add with the `*.json` include filter because Godot doesn't
treat JSON as a resource on its own. `tests/`, `tools/`, `docs/` and
`screenshots-tmp/` are left out.

`samples/` has a `.gdignore`, so Godot never packs it. The sample armour is
shipped as plain files next to the app instead (`samples/armour/` beside the
`.exe` / Linux binary, or beside `ArmourForge.app`), and in an exported build
the Add Armour dialog opens in that folder when it's there. The GitHub
Actions workflow and `tools/package_release.sh` add it, with `LICENSE.md` and
`assets/LICENSES.md`, to each download.

## Where files go at runtime

* `res://` is read-only inside the build. The app only reads from it.
* `user://` (the theme setting in `settings.cfg`) is
  `%APPDATA%\Godot\app_userdata\ArmourForge` on Windows,
  `~/.local/share/godot/app_userdata/ArmourForge` on Linux and
  `~/Library/Application Support/Godot/app_userdata/ArmourForge` on macOS:
  the same folder the editor uses, so a build and an editor run share it.
* Projects, imported armour and exported STL / CSV files go wherever you pick
  in the system file dialog. They use absolute paths, so nothing depends on
  where the app is installed.

## Exporting by hand in the editor

1. Install export templates once per Godot version: **Editor > Manage Export
   Templates > Download and Install** (about 1.3 GB; it must match the editor
   version exactly, 4.7.1 at the moment).
2. **Project > Export**, pick a preset, **Export Project**.

From a terminal (same templates needed):

```sh
godot --headless --import
godot --headless --export-release "Windows" build/windows/ArmourForge.exe
godot --headless --export-release "Linux"   build/linux/ArmourForge.x86_64
godot --headless --export-release "macOS"   build/macos/ArmourForge.zip
```

Then copy `samples/armour` next to the result if you want the samples.

## Making a release without GitHub Actions

`tools/package_release.sh` does the exports above, adds the samples,
`LICENSE.md` and `LICENSES.md`, and writes the three downloads plus `SHA256SUMS.txt` to
`dist/` (gitignored). It runs on Linux, macOS, or Git Bash / WSL on Windows,
with Godot 4.7.1 and its templates installed:

```sh
GODOT=/path/to/godot tools/package_release.sh v0.1.0
gh release create v0.1.0 dist/* --title "ArmourForge v0.1.0" --notes-file notes.md
```

Bump `application/file_version`, `product_version`, `short_version` and
`version` in `export_presets.cfg` first so the apps report the new version.

## GitHub Actions

`.github/workflows/build.yml` builds all three on Ubuntu, but it **only runs
when started by hand** (**Actions > Build > Run workflow**), since GitHub
Actions minutes aren't budgeted for this repository. Pushing a tag doesn't
start it; releases are made locally with `tools/package_release.sh` (above).
If you run it on a tag such as `v0.1.0`, it also attaches the downloads to
that release. Each run's downloads are under the run's **Artifacts**.

Godot and the templates are cached between runs, so only the first run
downloads them.

## Signing

### macOS

Without signing, the app is ad-hoc signed. It runs on the Mac that built it
and on Apple Silicon at all, but a Mac that downloads it shows "ArmourForge
can't be opened" (Gatekeeper). The user can still open it once via
**System Settings > Privacy & Security > Open Anyway**. Because macOS then
runs it from a randomised read-only location, the Add Armour dialog may not
start in the bundled samples folder.

To sign and notarise in the workflow, you need an Apple Developer Program
membership (99 USD a year) and these repository secrets
(**Settings > Secrets and variables > Actions**):

| Secret | What it is |
| --- | --- |
| `MACOS_CERTIFICATE_P12_BASE64` | Your **Developer ID Application** certificate and private key exported as a .p12, base64-encoded (`base64 -i cert.p12`) |
| `MACOS_CERTIFICATE_PASSWORD` | The .p12 password |
| `APPLE_API_ISSUER_ID` | App Store Connect API issuer ID (Users and Access > Integrations > App Store Connect API) |
| `APPLE_API_KEY_ID` | That API key's ID |
| `APPLE_API_KEY_P8_BASE64` | The downloaded `AuthKey_XXXX.p8`, base64-encoded |

With the certificate secrets the workflow signs with the hardened runtime
using [rcodesign](https://github.com/indygreg/apple-platform-rs); with the API
key too, it notarises and staples the ticket so the app opens without
warnings on any Mac. The bundle ID is `io.github.evanogainen.armourforge`
(macOS preset, Application > Bundle Identifier); change it before the first
signed release if you want another one.

### Windows

The .exe is unsigned, so Windows SmartScreen shows "Windows protected your
PC" the first few times people run a download (**More info > Run anyway**).
Removing that needs a code-signing certificate (for example Azure Trusted
Signing or an OV/EV certificate); it isn't set up here.

### Linux

No signing needed. Users may have to `chmod +x ArmourForge.x86_64` if their
unzip tool drops the permission (the `.tar.gz` keeps it). It needs Vulkan
drivers (the app uses the Forward+ renderer).

## Limits

* Only x86_64 builds for Windows and Linux (ARM can be added as more
  presets). macOS is universal.
* The macOS build is untested on a real Mac so far.
* Rendering is Forward+ (Vulkan / Direct3D 12 / Metal). Very old GPUs without
  Vulkan 1.0 won't run it.
