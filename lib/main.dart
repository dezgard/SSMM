import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

const String kBuildStamp = '2026-01-31 20:03';

const Color kAccent = Color(0xFF8F7CFF);
const Color kAccentSoft = Color(0xFFB38BFF);
const Color kPanel = Color(0xFF1B1531);
const Color kPanelDark = Color(0xFF140F25);
const Color kBackground = Color(0xFF0F0B1A);
const Color kButton = Color(0xFF2D2451);
const Color kMuted = Color(0xFF8C82D6);
const Color kMutedBright = Color(0xFFB9B1E6);
const String kSteamGameFolderName = 'Sector Space';

void main() {
  runApp(const ModManagerApp());
}

class ModManagerApp extends StatelessWidget {
  const ModManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      colorScheme: const ColorScheme.dark(
        primary: kAccent,
        secondary: kAccentSoft,
        surface: kPanel,
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: Colors.white,
      ),
      scaffoldBackgroundColor: kBackground,
      appBarTheme: const AppBarTheme(
        backgroundColor: kPanelDark,
        foregroundColor: Colors.white,
      ),
      textTheme: const TextTheme(
        bodyMedium: TextStyle(color: Colors.white),
        bodySmall: TextStyle(color: kMutedBright),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: kButton,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: Colors.white),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        labelStyle: TextStyle(color: kMutedBright),
        hintStyle: TextStyle(color: kMuted),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: Color(0xFF2E264F)),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: kAccent),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        textColor: Colors.white,
        iconColor: Colors.white,
        subtitleTextStyle: TextStyle(color: kMutedBright),
      ),
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Sector Space Mod Manager',
      theme: theme,
      home: const DashboardScreen(),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedTab = 0;
  bool _loading = false;

  final ModService _modService = ModService();
  final GamePatcherService _patcherService = GamePatcherService();
  final SettingsService _settingsService = SettingsService();
  Settings _settings = Settings.defaults();

  String _gamePath = '';
  final String _lastBuild = 'Never';
  String _lastPatch = 'Never';

  List<String> _conflicts = [];
  List<String> _patchLog = [];
  String _logText = '';

  List<ModEntry> _mods = [];

  late final TextEditingController _gamePathController;
  late final TextEditingController _modsRootController;
  late final TextEditingController _steamGameFolderController;

  @override
  void initState() {
    super.initState();
    _gamePathController = TextEditingController(text: _gamePath);
    _modsRootController = TextEditingController(text: '');
    _steamGameFolderController = TextEditingController(text: '');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _bootstrap();
    });
  }

  @override
  void dispose() {
    _gamePathController.dispose();
    _modsRootController.dispose();
    _steamGameFolderController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    await _loadSettings();
    await _ensureSteamFolderAndCopy();
    await _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final modsRoot = _modsRootController.text.trim();
      final mods = await _modService.discoverMods(modsRoot);
      if (!mounted) return;
      setState(() {
        _mods = mods;
        _patchLog = [];
      });
      _conflicts = _modService.scanConflicts(
        _mods
            .where((m) => m.enabled)
            .map((m) => ModJar(m.displayName, m.jarPath)),
      );
      await _writeConflictLog(_conflicts);
      if (mounted) setState(() {});
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadSettings() async {
    _settings = await _settingsService.load();
    _gamePath = _settings.gamePath;
    _gamePathController.text = _settings.gamePath;
    _modsRootController.text = _settings.modsRoot;
    _steamGameFolderController.text = _settings.steamGameFolder;
    if (mounted) setState(() {});
  }

  Future<void> _saveSettings() async {
    _settings = _settings.copyWith(
      gamePath: _gamePathController.text.trim(),
      modsRoot: _modsRootController.text.trim(),
      steamGameFolder: _steamGameFolderController.text.trim(),
    );
    await _settingsService.save(_settings);
  }

  Future<void> _ensureSteamFolderAndCopy() async {
    if (_steamGameFolderController.text.trim().isNotEmpty) return;

    final steamFolder = await _resolveSteamGameFolder();
    if (steamFolder == null) return;

    _steamGameFolderController.text = steamFolder;
    if (mounted) setState(() {});

    await _showInfoDialog(
      'Steam Game Folder Found',
      'Steam game folder detected at:\n\n$steamFolder\n\n'
          'Select a destination folder for the standalone copy.',
    );

    final installRoot = await _pickFolder('');
    if (installRoot == null) return;

    final target = p.join(installRoot, kSteamGameFolderName);

    final proceed = await _confirmCopy(
      target,
      'The game will be copied to:\n\n$target\n\n'
      'If the folder already exists, its contents will be moved to a '
      'timestamped backup folder before copying.',
    );
    if (!proceed) return;

    await _prepareDestination(target);
    await _copyDirectory(Directory(steamFolder), Directory(target));
    await Directory(p.join(target, 'mods')).create(recursive: true);

    _gamePathController.text = target;
    _gamePath = target;
    _modsRootController.text = p.join(target, 'mods');
    await _saveSettings();
    if (mounted) setState(() {});
  }

  Future<String?> _resolveSteamGameFolder() async {
    final auto = await _findSteamGameFolder();
    if (auto != null) return auto;

    await _showInfoDialog(
      'Locate Steam Game Folder',
      'We could not auto-detect the Steam game folder.\n\n'
          'Please select the Steam game folder for Sector Space.',
    );
    return await _pickFolder('');
  }

  Future<String?> _findSteamGameFolder() async {
    final steamRoots = <String>[];
    final pf86 = Platform.environment['ProgramFiles(x86)'];
    final pf = Platform.environment['ProgramFiles'];
    if (pf86 != null && pf86.isNotEmpty) {
      steamRoots.add(p.join(pf86, 'Steam'));
    }
    if (pf != null && pf.isNotEmpty) {
      steamRoots.add(p.join(pf, 'Steam'));
    }
    for (var code = 'C'.codeUnitAt(0); code <= 'Z'.codeUnitAt(0); code++) {
      steamRoots.add('${String.fromCharCode(code)}:\\Steam');
    }

    final libraryFolders = <String>{};
    for (final root in steamRoots) {
      final vdfPath = p.join(root, 'steamapps', 'libraryfolders.vdf');
      if (File(vdfPath).existsSync()) {
        libraryFolders.addAll(await _parseLibraryFolders(vdfPath));
      }
      final commonPath = p.join(root, 'steamapps', 'common');
      if (Directory(commonPath).existsSync()) {
        libraryFolders.add(p.join(root, 'steamapps'));
      }
    }

    final libraries = libraryFolders.isNotEmpty
        ? libraryFolders.toList()
        : steamRoots.map((r) => p.join(r, 'steamapps')).toList();

    for (final library in libraries) {
      final candidate = p.join(library, 'common', kSteamGameFolderName);
      if (Directory(candidate).existsSync()) {
        return candidate;
      }
    }
    return null;
  }

  Future<List<String>> _parseLibraryFolders(String vdfPath) async {
    try {
      final text = await File(vdfPath).readAsString();
      final matches =
          RegExp(r'"path"\\s+"([^"]+)"', caseSensitive: false)
              .allMatches(text);
      final paths = <String>[];
      for (final match in matches) {
        final raw = match.group(1);
        if (raw == null || raw.trim().isEmpty) continue;
        paths.add(raw.replaceAll(r'\\', r'\'));
      }
      return paths;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _prepareDestination(String targetPath) async {
    final dest = Directory(targetPath);
    if (!dest.existsSync()) {
      await dest.create(recursive: true);
      return;
    }
    final backup = Directory('${dest.path}_backup_${_backupStamp()}');
    await backup.create(recursive: true);
    await for (final entity in dest.list(recursive: false)) {
      final name = p.basename(entity.path);
      await entity.rename(p.join(backup.path, name));
    }
  }

  String _backupStamp() {
    String two(int v) => v.toString().padLeft(2, '0');
    final now = DateTime.now();
    return '${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }

  Future<void> _copyDirectory(Directory source, Directory target) async {
    await target.create(recursive: true);
    await for (final entity in source.list(recursive: false)) {
      final name = p.basename(entity.path);
      final newPath = p.join(target.path, name);
      if (entity is Directory) {
        await _copyDirectory(entity, Directory(newPath));
      } else if (entity is File) {
        await entity.copy(newPath);
      }
    }
  }

  Future<void> _showInfoDialog(String title, String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmCopy(String target, String message) async {
    if (!mounted) return false;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Copy'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _loadLogs() async {
    final gamePath = _gamePathController.text.trim();
    if (gamePath.isEmpty) {
      setState(() => _logText = '');
      return;
    }
    final logPath = p.join(gamePath, 'console.txt');
    final text = await File(logPath).readAsString().catchError((_) => '');
    if (!mounted) return;
    setState(() => _logText = text);
  }

  Future<void> _patchGameJar() async {
    final gamePath = _gamePathController.text.trim();
    if (gamePath.isEmpty) {
      _showMessage('Game Folder is empty.', isError: true);
      return;
    }
    setState(() => _loading = true);
    try {
      await _appendPatchLogToFile(['Patch start', 'Game: $gamePath']);
      final result = await _patcherService.patchGameJar(gamePath);
      _lastPatch = DateTime.now()
          .toIso8601String()
          .replaceFirst('T', ' ')
          .split('.')
          .first;
      if (!mounted) return;
      setState(() {
        _loading = false;
        _patchLog = result.logEntries;
      });
      await _appendPatchLogToFile(result.logEntries);
      _showMessage(result.message, isError: !result.success);
    } catch (e, stack) {
      if (!mounted) return;
      setState(() => _loading = false);
      await _appendPatchLogToFile(['Patch error', e.toString(), stack.toString()]);
      _showMessage('Patch failed: $e', isError: true);
    }
  }

  Future<void> _restoreGameJar() async {
    final gamePath = _gamePathController.text.trim();
    if (gamePath.isEmpty) {
      _showMessage('Game Folder is empty.', isError: true);
      return;
    }
    setState(() => _loading = true);
    final result = await _patcherService.restoreBackup(gamePath);
    _lastPatch = DateTime.now()
        .toIso8601String()
        .replaceFirst('T', ' ')
        .split('.')
        .first;
    if (!mounted) return;
    setState(() {
      _loading = false;
      _patchLog = result.logEntries;
    });
    _showMessage(result.message, isError: !result.success);
  }

  Future<void> _appendPatchLogToFile(List<String> entries) async {
    final exePath = Platform.resolvedExecutable;
    final exeLower = exePath.toLowerCase();
    final exeDir = (exeLower.endsWith('dart.exe') || exeLower.endsWith('dart'))
        ? Directory.current.path
        : File(exePath).parent.path;
    final logFile = File(p.join(exeDir, 'patch_log.txt'));
    final now = DateTime.now().toIso8601String();
    final buffer = StringBuffer();
    buffer.writeln('--- Patch Run $now ---');
    for (final line in entries) {
      buffer.writeln(line);
    }
    buffer.writeln('');
    await logFile.writeAsString(buffer.toString(), mode: FileMode.append);
  }

  Future<void> _writeConflictLog(List<String> conflicts) async {
    if (conflicts.isEmpty) return;
    final gamePath = _gamePathController.text.trim();
    if (gamePath.isEmpty) return;
    final logFile = File(p.join(gamePath, 'mod_startup.txt'));
    final buffer = StringBuffer();
    for (final line in conflicts) {
      buffer.writeln(line);
    }
    await logFile.writeAsString(buffer.toString(), mode: FileMode.append);
  }

  Future<void> _openFolder(String path) async {
    if (path.trim().isEmpty) return;
    final dir = Directory(path);
    if (!dir.existsSync()) return;
    await Process.run('explorer.exe', [dir.path]);
  }

  Future<String?> _pickFolder(String initialPath) async {
    final escaped = initialPath.replaceAll("'", "''");
    final script = [
      "Add-Type -AssemblyName System.Windows.Forms;",
      r"$dialog = New-Object System.Windows.Forms.FolderBrowserDialog;",
      if (initialPath.trim().isNotEmpty) "\$dialog.SelectedPath = '$escaped';",
      r"if ($dialog.ShowDialog() -eq 'OK') { Write-Output $dialog.SelectedPath }",
    ].join(' ');
    final result = await Process.run(
      'powershell',
      ['-NoProfile', '-Command', script],
    );
    final output = (result.stdout ?? '').toString().trim();
    return output.isEmpty ? null : output;
  }

  Future<void> _browseForPath(
    TextEditingController controller,
    ValueChanged<String> onChanged,
  ) async {
    final picked = await _pickFolder(controller.text);
    if (picked == null) return;
    controller.text = picked;
    onChanged(picked);
    setState(() {});
  }

  Future<void> _applyModChanges() async {
    setState(() => _loading = true);
    final failed = <String>[];
    try {
      for (final mod in _mods) {
        final onDiskEnabled = _isModEnabledOnDisk(mod);
        if (mod.enabled == onDiskEnabled) {
          continue;
        }
        final ok = await _modService.setModEnabled(mod, mod.enabled);
        if (!ok) {
          failed.add(mod.displayName);
        }
      }
      await _loadAll();
      if (failed.isNotEmpty) {
        _showMessage(
          'Failed to toggle: ${failed.join(', ')}',
          isError: true,
        );
      }
    } catch (e) {
      _showMessage('Failed to apply mod changes: $e', isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isModEnabledOnDisk(ModEntry mod) =>
      !mod.jarPath.toLowerCase().endsWith('.disabled');

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.redAccent : kButton,
      ),
    );
  }

  int get _enabledCount => _mods.where((m) => m.enabled).length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          _buildSidebar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildHeader(),
                  const SizedBox(height: 16),
                  _buildCards(),
                  const SizedBox(height: 16),
                  Expanded(child: _buildTabs()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 240,
      color: kPanelDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sector Space',
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFC9C3FF))),
                Text('Mod Manager',
                    style: TextStyle(fontSize: 12, color: kMuted)),
              ],
            ),
          ),
          _navButton('Dashboard', 0),
          _navButton('Mods', 1),
          _navButton('Conflicts', 2),
          _navButton('Logs', 3),
          _navButton('Settings', 4),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: ElevatedButton(
              onPressed: _loading ? null : () {},
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 44),
                backgroundColor: kAccent,
              ),
              child: const Text('Launch Game'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _navButton(String label, int tabIndex) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: TextButton(
        onPressed: () => setState(() => _selectedTab = tabIndex),
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor:
              _selectedTab == tabIndex ? const Color(0xFF231A3D) : Colors.transparent,
          minimumSize: const Size(double.infinity, 40),
          alignment: Alignment.centerLeft,
        ),
        child: Text(label),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kPanel,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Build',
                  style: TextStyle(color: Color(0xFFC9C3FF), fontSize: 12)),
              Text(kBuildStamp,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text('Game Path',
                  style: TextStyle(color: kMuted, fontSize: 12)),
              Text(_gamePath, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCards() {
    return Row(
      children: [
        _statCard('Enabled Mods', _enabledCount.toString()),
        const SizedBox(width: 12),
        _statCard('Conflicts', _conflicts.length.toString()),
        const SizedBox(width: 12),
        _statCard('Last Build', _lastBuild),
        const SizedBox(width: 12),
        _statCard('Last Patch', _lastPatch),
      ],
    );
  }

  Widget _statCard(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: kPanel,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: kMuted)),
            const SizedBox(height: 8),
            Text(value,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _buildTabs() {
    return Container(
      decoration: BoxDecoration(
        color: kPanel,
        borderRadius: BorderRadius.circular(10),
      ),
      child: IndexedStack(
        index: _selectedTab,
        children: [
          _dashboardTab(),
          _modsTab(),
          _conflictsTab(),
          _logsTab(),
          _settingsTab(),
        ],
      ),
    );
  }

  Widget _dashboardTab() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ElevatedButton(
                onPressed: _loading ? null : _loadAll,
                style: ElevatedButton.styleFrom(backgroundColor: kButton),
                child: const Text('Refresh'),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _loading ? null : _patchGameJar,
                style: ElevatedButton.styleFrom(backgroundColor: kButton),
                child: const Text('Patch Game Jar'),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _loading ? null : _restoreGameJar,
                style: ElevatedButton.styleFrom(backgroundColor: kButton),
                child: const Text('Restore Original'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Active Mods: $_enabledCount',
              style: const TextStyle(color: kMuted)),
          const SizedBox(height: 8),
          const Text('Recent Conflicts', style: TextStyle(fontSize: 14)),
          const SizedBox(height: 8),
          Expanded(
            child: _conflicts.isEmpty
                ? const Center(
                    child: Text('No conflicts detected.',
                        style: TextStyle(color: kMuted)),
                  )
                : ListView.separated(
                    itemCount: _conflicts.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: Color(0xFF2E264F)),
                    itemBuilder: (context, index) {
                      return ListTile(
                        title: Text(_conflicts[index]),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 12),
          const Text('Patch Log', style: TextStyle(fontSize: 14)),
          const SizedBox(height: 8),
          Expanded(
            child: _patchLog.isEmpty
                ? const Center(
                    child: Text('No patch activity yet.',
                        style: TextStyle(color: kMuted)),
                  )
                : Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kBackground,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: ListView.builder(
                      itemCount: _patchLog.length,
                      itemBuilder: (context, index) {
                        return Text(
                          _patchLog[index],
                          style: const TextStyle(
                              fontFamily: 'Consolas', fontSize: 12),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _modsTab() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              ElevatedButton(
                onPressed: _loading ? null : _loadAll,
                style: ElevatedButton.styleFrom(backgroundColor: kButton),
                child: const Text('Refresh'),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _loading ? null : _applyModChanges,
                style: ElevatedButton.styleFrom(backgroundColor: kButton),
                child: const Text('Apply'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView.separated(
              itemCount: _mods.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: Color(0xFF2E264F)),
              itemBuilder: (context, index) {
                final mod = _mods[index];
                return ListTile(
                  title: Text(mod.displayName),
                  subtitle:
                      Text('${mod.manifest.version} • ${mod.manifest.author}'),
                  trailing: Switch(
                    value: mod.enabled,
                    onChanged: (value) {
                      setState(() => mod.enabled = value);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _conflictsTab() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: _conflicts.isEmpty
          ? const Center(
              child: Text('No conflicts detected.',
                  style: TextStyle(color: kMuted)),
            )
          : ListView.separated(
              itemCount: _conflicts.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: Color(0xFF2E264F)),
              itemBuilder: (context, index) {
                return ListTile(title: Text(_conflicts[index]));
              },
            ),
    );
  }

  Widget _logsTab() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              ElevatedButton(
                onPressed: _loading ? null : _loadLogs,
                style: ElevatedButton.styleFrom(backgroundColor: kButton),
                child: const Text('Refresh Logs'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: kBackground,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SingleChildScrollView(
                child: Text(_logText,
                    style:
                        const TextStyle(fontFamily: 'Consolas', fontSize: 12)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _settingsTab() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          _settingsRow(
            label: 'Game Folder',
            controller: _gamePathController,
            onChanged: (value) => setState(() => _gamePath = value),
            onOpen: () => _openFolder(_gamePathController.text),
            onBrowse: () => _browseForPath(
              _gamePathController,
              (value) => setState(() => _gamePath = value),
            ),
          ),
          const SizedBox(height: 8),
          _settingsRow(
            label: 'Mods Folder',
            controller: _modsRootController,
            onChanged: (value) {},
            onOpen: () => _openFolder(_modsRootController.text),
            onBrowse: () => _browseForPath(
              _modsRootController,
              (value) {},
            ),
          ),
          const SizedBox(height: 8),
          _settingsRow(
            label: 'Steam Game Folder',
            controller: _steamGameFolderController,
            onChanged: (value) {},
            onOpen: () => _openFolder(_steamGameFolderController.text),
            onBrowse: () => _browseForPath(
              _steamGameFolderController,
              (value) {},
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              ElevatedButton(
                onPressed: _loading
                    ? null
                    : () async {
                        setState(() => _loading = true);
                        await _saveSettings();
                        await _loadAll();
                        if (mounted) setState(() => _loading = false);
                      },
                style: ElevatedButton.styleFrom(backgroundColor: kAccent),
                child: const Text('Save Settings'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _settingsRow({
    required String label,
    required TextEditingController controller,
    required ValueChanged<String> onChanged,
    required VoidCallback onOpen,
    required VoidCallback onBrowse,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 120,
          child: Text(label, style: const TextStyle(color: kMuted)),
        ),
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
        ),
        const SizedBox(width: 8),
        ElevatedButton(
          onPressed: onOpen,
          style: ElevatedButton.styleFrom(backgroundColor: kButton),
          child: const Text('Open'),
        ),
        const SizedBox(width: 8),
        ElevatedButton(
          onPressed: onBrowse,
          style: ElevatedButton.styleFrom(backgroundColor: kButton),
          child: const Text('Browse'),
        ),
      ],
    );
  }
}

class ModManifest {
  final String id;
  final String name;
  final String version;
  final String author;
  final int priority;

  const ModManifest({
    required this.id,
    required this.name,
    required this.version,
    required this.author,
    required this.priority,
  });

  factory ModManifest.fromJson(Map<String, dynamic> json) {
    return ModManifest(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      version: json['version'] ?? '',
      author: json['author'] ?? '',
      priority: json['priority'] ?? 0,
    );
  }
}

class Settings {
  final String gamePath;
  final String modsRoot;
  final String steamGameFolder;

  Settings({
    required this.gamePath,
    required this.modsRoot,
    required this.steamGameFolder,
  });

  factory Settings.defaults() => Settings(
        gamePath: '',
        modsRoot: '',
        steamGameFolder: '',
      );

  Settings copyWith({
    String? gamePath,
    String? modsRoot,
    String? steamGameFolder,
  }) {
    return Settings(
      gamePath: gamePath ?? this.gamePath,
      modsRoot: modsRoot ?? this.modsRoot,
      steamGameFolder: steamGameFolder ?? this.steamGameFolder,
    );
  }

  Map<String, dynamic> toJson() => {
        'gamePath': gamePath,
        'modsRoot': modsRoot,
        'steamGameFolder': steamGameFolder,
      };

  factory Settings.fromJson(Map<String, dynamic> json) => Settings(
        gamePath: json['gamePath'] ?? '',
        modsRoot: json['modsRoot'] ?? '',
        steamGameFolder: json['steamGameFolder'] ?? '',
      );
}

class SettingsService {
  String get _settingsPath {
    final exePath = Platform.resolvedExecutable;
    final exeLower = exePath.toLowerCase();
    if (exeLower.endsWith('dart.exe') || exeLower.endsWith('dart')) {
      return p.join(Directory.current.path, 'settings.json');
    }
    return p.join(File(exePath).parent.path, 'settings.json');
  }

  Future<Settings> load() async {
    final file = File(_settingsPath);
    if (!file.existsSync()) return Settings.defaults();
    try {
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return Settings.fromJson(data);
    } catch (_) {
      return Settings.defaults();
    }
  }

  Future<void> save(Settings settings) async {
    final file = File(_settingsPath);
    await file.parent.create(recursive: true);
    await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(settings.toJson()));
  }
}

class PatchResult {
  final bool success;
  final String message;
  final List<String> logEntries;

  PatchResult(this.success, this.message, this.logEntries);
}

class GamePatcherService {
  static const String _jarRsrcMain =
      'org.eclipse.jdt.internal.jarinjarloader.JarRsrcLoader';
  static const String _rsrcMainAttr = 'Rsrc-Main-Class';
  static const String _rsrcClassPathAttr = 'Rsrc-Class-Path';
  static const String _patchedAttr = 'SSMM-Patched';

  Future<PatchResult> patchGameJar(
    String gamePath, {
    bool forceRepatch = false,
  }) async {
    final log = <String>[];
    final gameJar = File(p.join(gamePath, 'Sector Space.jar'));
    if (!gameJar.existsSync()) {
      return PatchResult(false, 'Game jar not found.', log);
    }
    final backupJar = File(p.join(gamePath, 'Sector Space.bak'));
    if (!backupJar.existsSync()) {
      await gameJar.rename(backupJar.path);
      await backupJar.copy(gameJar.path);
      log.add('Backup created: ${backupJar.path}');
    }

    final payloadFiles = await _loadEmbeddedPayload();
    if (payloadFiles.isEmpty) {
      return PatchResult(false, 'Patch payload is missing.', log);
    }

    final jarTool = _resolveJarTool(gamePath);
    if (jarTool == null) {
      return PatchResult(false, 'jar tool not found.', log);
    }

    final manifest = await _readManifestWithJar(gameJar.path, jarTool);
    if (manifest.isEmpty) {
      return PatchResult(false, 'Failed to read jar manifest.', log);
    }

    final alreadyPatched = manifest[_patchedAttr] == '1';
    if (alreadyPatched && !forceRepatch) {
      log.add('Patch skipped (already patched).');
      return PatchResult(true, 'Game jar already patched.', log);
    }

    final currentMain = manifest['Main-Class']?.trim();
    final currentRsrcMain = manifest[_rsrcMainAttr]?.trim();
    final currentRsrcClassPath = manifest[_rsrcClassPathAttr]?.trim();

    String? resolvedRsrcMain;
    if (currentRsrcMain != null && currentRsrcMain.isNotEmpty) {
      resolvedRsrcMain = currentRsrcMain;
    } else if (currentMain != null &&
        currentMain.isNotEmpty &&
        currentMain != _jarRsrcMain) {
      resolvedRsrcMain = currentMain;
    }
    if (resolvedRsrcMain == null || resolvedRsrcMain.isEmpty) {
      return PatchResult(
          false, 'Unable to determine the game main class.', log);
    }
    final resolvedRsrcClassPath =
        (currentRsrcClassPath == null || currentRsrcClassPath.isEmpty)
            ? './'
            : currentRsrcClassPath;

    final tempDir = await Directory.systemTemp.createTemp('ssmm_patch_');
    final payloadDir = Directory(p.join(tempDir.path, 'payload'));
    await payloadDir.create(recursive: true);
    for (final entry in payloadFiles) {
      final outPath = p.join(payloadDir.path, entry.relativePath);
      await File(outPath).parent.create(recursive: true);
      await File(outPath).writeAsBytes(entry.bytes);
    }

    final manifestFile = File(p.join(tempDir.path, 'MANIFEST.MF'));
    final manifestText = _buildManifest({
      'Manifest-Version': '1.0',
      'Main-Class': _jarRsrcMain,
      _rsrcMainAttr: resolvedRsrcMain,
      _rsrcClassPathAttr: resolvedRsrcClassPath,
      _patchedAttr: '1',
    });
    await manifestFile.writeAsString(manifestText);

    final updateManifest = await Process.run(
      jarTool,
      ['umf', manifestFile.path, gameJar.path],
    );
    if (updateManifest.exitCode != 0) {
      log.add('Manifest update failed: ${updateManifest.stderr}');
      return PatchResult(false, 'Failed to update manifest.', log);
    }

    final updatePayload = await Process.run(
      jarTool,
      ['uf', gameJar.path, '-C', payloadDir.path, '.'],
    );
    if (updatePayload.exitCode != 0) {
      log.add('Payload update failed: ${updatePayload.stderr}');
      return PatchResult(false, 'Failed to inject payload.', log);
    }

    try {
      await tempDir.delete(recursive: true);
      log.add('Temp folder cleaned.');
    } catch (_) {
      log.add('Temp folder cleanup failed.');
    }

    for (final entry in payloadFiles) {
      log.add('Injected: ${entry.relativePath}');
    }
    return PatchResult(true, 'Game jar patched successfully.', log);
  }

  Future<PatchResult> restoreBackup(String gamePath) async {
    final log = <String>[];
    final gameJar = File(p.join(gamePath, 'Sector Space.jar'));
    final backupJar = File(p.join(gamePath, 'Sector Space.bak'));
    if (!backupJar.existsSync()) {
      return PatchResult(false, 'Backup jar not found.', log);
    }
    if (gameJar.existsSync()) {
      await gameJar.delete();
    }
    await backupJar.copy(gameJar.path);
    log.add('Restored backup: ${backupJar.path}');
    return PatchResult(true, 'Original jar restored.', log);
  }

  Future<List<_PayloadEntry>> _loadEmbeddedPayload() async {
    try {
      final manifestData =
          await rootBundle.loadString('assets/patch_payload/manifest.json');
      final manifest = jsonDecode(manifestData);
      if (manifest is! List) return const [];
      final entries = <_PayloadEntry>[];
      for (final entry in manifest) {
        if (entry is! String || entry.trim().isEmpty) continue;
        final assetPath = 'assets/patch_payload/$entry';
        final data = await rootBundle.load(assetPath);
        final bytes = data.buffer.asUint8List();
        entries.add(_PayloadEntry(entry, bytes));
      }
      return entries;
    } catch (_) {
      return const [];
    }
  }

  String? _resolveJarTool(String gamePath) {
    final localJar = File(p.join(gamePath, 'jre-win', 'bin', 'jar.exe'));
    if (localJar.existsSync()) return localJar.path;
    final javaHome = Platform.environment['JAVA_HOME'];
    if (javaHome != null && javaHome.isNotEmpty) {
      final jar = File(p.join(javaHome, 'bin', 'jar.exe'));
      if (jar.existsSync()) return jar.path;
    }
    return 'jar';
  }

  Future<Map<String, String>> _readManifestWithJar(
      String jarPath, String jarTool) async {
    final result = await Process.run(jarTool, ['xf', jarPath, 'META-INF/MANIFEST.MF']);
    if (result.exitCode != 0) return const {};
    final manifestFile = File(p.join(Directory.current.path, 'META-INF', 'MANIFEST.MF'));
    if (!manifestFile.existsSync()) return const {};
    final text = await manifestFile.readAsString();
    try {
      await manifestFile.delete();
      final metaDir = Directory(p.join(Directory.current.path, 'META-INF'));
      if (metaDir.existsSync()) {
        await metaDir.delete(recursive: true);
      }
    } catch (_) {}
    return _parseManifest(text);
  }

  Map<String, String> _parseManifest(String text) {
    final map = <String, String>{};
    String? currentKey;
    for (final rawLine in text.split(RegExp(r'\r?\n'))) {
      if (rawLine.isEmpty) continue;
      if (rawLine.startsWith(' ')) {
        if (currentKey != null) {
          map[currentKey] = (map[currentKey] ?? '') + rawLine.substring(1);
        }
        continue;
      }
      final idx = rawLine.indexOf(':');
      if (idx <= 0) continue;
      currentKey = rawLine.substring(0, idx).trim();
      final value = rawLine.substring(idx + 1).trimLeft();
      map[currentKey] = value;
    }
    return map;
  }

  String _buildManifest(Map<String, String> map) {
    final ordered = <String, String>{};
    if (map.containsKey('Manifest-Version')) {
      ordered['Manifest-Version'] = map['Manifest-Version']!;
    } else {
      ordered['Manifest-Version'] = '1.0';
    }
    for (final entry in map.entries) {
      if (entry.key == 'Manifest-Version') continue;
      ordered[entry.key] = entry.value;
    }
    final buffer = StringBuffer();
    for (final entry in ordered.entries) {
      buffer.writeln('${entry.key}: ${entry.value}');
    }
    buffer.writeln();
    return buffer.toString();
  }
}

class _PayloadEntry {
  final String relativePath;
  final List<int> bytes;

  _PayloadEntry(this.relativePath, this.bytes);
}

class ModJar {
  final String name;
  final String jarPath;

  ModJar(this.name, this.jarPath);
}

class ModEntry {
  final String folderPath;
  String jarPath;
  final ModManifest manifest;
  bool enabled;

  ModEntry({
    required this.folderPath,
    required this.jarPath,
    required this.manifest,
    required this.enabled,
  });

  String get displayName => manifest.name.isEmpty ? manifest.id : manifest.name;
}

class ModService {
  Future<List<ModEntry>> discoverMods(String modsRoot) async {
    final result = <ModEntry>[];
    final root = Directory(modsRoot);
    if (!root.existsSync()) return result;

    final seenJars = <String>{};
    for (final dir in root.listSync().whereType<Directory>()) {
      final manifestPath = p.join(dir.path, 'manifest.json');
      final contentJar = p.join(dir.path, 'content.jar');
      final jarPath = _resolveModJar(dir, contentJar);
      if (!File(manifestPath).existsSync() || jarPath == null) {
        continue;
      }
      final isDisabled = jarPath.toLowerCase().endsWith('.disabled');
      try {
        final data = jsonDecode(await File(manifestPath).readAsString())
            as Map<String, dynamic>;
        final manifest = ModManifest.fromJson(data);
        if (manifest.id.isEmpty) continue;
        result.add(ModEntry(
          folderPath: dir.path,
          jarPath: jarPath,
          manifest: manifest,
          enabled: !isDisabled,
        ));
        seenJars.add(p.normalize(jarPath).toLowerCase());
      } catch (_) {}
    }

    for (final file in root.listSync().whereType<File>()) {
      final lower = file.path.toLowerCase();
      final isJar = lower.endsWith('.jar');
      final isDisabled = lower.endsWith('.disabled');
      if (!isJar && !isDisabled) continue;

      if (isDisabled) {
        final jarCandidate =
            file.path.substring(0, file.path.length - '.disabled'.length);
        if (File(jarCandidate).existsSync()) {
          continue;
        }
      }

      final jarKey = p.normalize(file.path).toLowerCase();
      if (seenJars.contains(jarKey)) continue;

      final baseName = isDisabled
          ? p.basename(file.path).substring(
              0, p.basename(file.path).length - '.disabled'.length)
          : p.basenameWithoutExtension(file.path);

      final manifest = ModManifest(
        id: baseName,
        name: baseName,
        version: '',
        author: '',
        priority: 0,
      );

      result.add(ModEntry(
        folderPath: root.path,
        jarPath: file.path,
        manifest: manifest,
        enabled: !isDisabled,
      ));
    }

    return result;
  }

  List<String> scanConflicts(Iterable<ModJar> mods) {
    final firstOwner = <String, String>{};
    final conflicts = <String>{};
    for (final mod in mods) {
      final file = File(mod.jarPath);
      if (!file.existsSync()) continue;
      final input = InputFileStream(mod.jarPath);
      final archive = ZipDecoder().decodeBuffer(input);
      for (final entry in archive.files) {
        if (!entry.isFile) continue;
        final name = entry.name;
        if (name.toLowerCase() == 'meta-inf/manifest.mf') continue;
        if (!firstOwner.containsKey(name)) {
          firstOwner[name] = mod.name;
        } else {
          conflicts.add('ModConflict: $name provided by '
              '${firstOwner[name]} and ${mod.name}');
        }
      }
      input.close();
    }
    final list = conflicts.toList();
    list.sort();
    return list;
  }

  Future<bool> setModEnabled(ModEntry mod, bool enabled) async {
    final file = File(mod.jarPath);
    if (!file.existsSync()) return false;

    final lower = file.path.toLowerCase();
    final isDisabled = lower.endsWith('.disabled');
    if (enabled && !isDisabled) return true;
    if (!enabled && isDisabled) return true;

    final targetPath = enabled
        ? file.path.substring(0, file.path.length - '.disabled'.length)
        : '${file.path}.disabled';

    if (enabled && File(targetPath).existsSync()) {
      await file.delete();
      mod.jarPath = targetPath;
      mod.enabled = enabled;
      return true;
    }

    final renamed = await file.rename(targetPath);
    mod.jarPath = renamed.path;
    mod.enabled = enabled;
    return true;
  }

  String? _resolveModJar(Directory dir, String contentJarPath) {
    final disabledContentJar = '$contentJarPath.disabled';
    if (File(contentJarPath).existsSync()) {
      return contentJarPath;
    }
    if (File(disabledContentJar).existsSync()) {
      return disabledContentJar;
    }
    final files = dir.listSync().whereType<File>().toList();
    final enabledJars =
        files.where((f) => f.path.toLowerCase().endsWith('.jar')).toList();
    if (enabledJars.isNotEmpty) {
      enabledJars
          .sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
      return enabledJars.first.path;
    }
    final disabledJars = files
        .where((f) => f.path.toLowerCase().endsWith('.jar.disabled'))
        .toList();
    if (disabledJars.isEmpty) return null;
    disabledJars
        .sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    return disabledJars.first.path;
  }
}
