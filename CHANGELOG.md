# Changelog

## 2026-02-22
- Removed Profiles tab and related UI.
- Added Apply button in Mods tab to toggle mod files on disk.
- Restored Dashboard patch button label to "Patch Game Jar" (no-op).
- Wired Logs tab to read game console log from selected Game Folder.
- Cleared default Game Folder and Mods Folder values.
- Auto-detect Steam Game Folder when blank; prompt for independent install location and copy with backup if destination exists.
- Added user prompts for Steam detection and copy confirmation.
- Create a mods folder automatically after copying the Steam game.
- Added settings persistence and auto-save after auto-fill/copy.
- Added flattened patch payload files folder under Updated_SSMM.
- Added mod conflict detection with log output and UI display.
- Fixed conflict scanner archive decoding for archive 3.x.
- Added custom bootstrap patch payload and game-jar patch/restore logic.
- Ensure patch payload class files are bundled in Flutter assets.
- Switched patcher to use jar tool for reliable jar updates.
- Replaced patch payload with legacy jar-in-jar loader classes and updated manifest handling.
