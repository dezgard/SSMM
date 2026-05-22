# Sector Space Mod Manager

Sector Space Mod Manager is a Windows-first Flutter desktop app for managing
Sector Space mod jars, patching the game jar, and checking for common mod
conflicts before launch.

The app was built for local mod testing workflows. It keeps the user-facing
actions in one place: point it at a game folder, point it at a mods folder,
toggle mods on or off, patch or restore the game jar, and read the game log.

## Features

- Detects common Steam install locations for Sector Space.
- Can copy a Steam install to a standalone working folder before patching.
- Stores game folder, mods folder, and Steam source folder settings locally.
- Discovers mods from folders containing `manifest.json` plus `content.jar`.
- Toggles mods by enabling or disabling jar files on disk.
- Scans enabled mod jars for duplicate file entries and reports conflicts.
- Writes conflict and patch activity logs beside the selected game folder.
- Patches the Sector Space game jar with an embedded payload.
- Restores the original game jar from the backup created by the patch step.
- Reads `console.txt` from the selected game folder.

## Repository Layout

- `lib/main.dart` - Flutter app UI, settings, mod discovery, conflict scan,
  patch, restore, and log-viewer logic.
- `assets/patch_payload/` - bundled class-file payload used by the patcher.
- `patch_src/` - Java bootstrap source kept for reference and future payload
  rebuild work.
- `windows/`, `android/`, `linux/`, `macos/`, `ios/`, `web/` - Flutter
  platform project files.
- `CHANGELOG.md` - notes from the original work sessions.

## Build Requirements

- Flutter with Dart SDK `^3.5.4`
- Windows desktop support enabled in Flutter
- Visual Studio Build Tools with the C++ desktop workload for Windows builds

## Build And Run

```powershell
flutter pub get
flutter run -d windows
```

For a release build:

```powershell
flutter build windows --release
```

The Windows output is written under:

```text
build/windows/x64/runner/Release/
```

## Patch Payload Notes

The patcher depends on the class files listed in
`assets/patch_payload/manifest.json` and declared in `pubspec.yaml`. These
files are intentionally committed even though other `.class` files are ignored.

The current payload contains compiled classes from the active mod-manager work
copy. Not every payload class has matching Java source in this repository. If a
Sector Space update changes the game classes used by the payload, rebuild or
replace the payload before publishing a user-facing release.

Always test patching against a copied game folder first. The app creates a jar
backup before patching and has a restore action, but game installs should still
be treated as fragile.
