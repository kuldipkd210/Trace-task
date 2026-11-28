import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:path/path.dart' as p;

class HotkeyService {
  static final HotkeyService instance = HotkeyService._();
  HotkeyService._();

  static const String _linuxAppId = 'com.tracetask.tracetask';

  HotKey? _registeredHotKey;

  Future<void> initialize({required Future<void> Function() onTrigger}) async {
    try {
      if (Platform.isLinux) {
        await _ensureLinuxDesktopEntry();
      }

      await hotKeyManager.unregisterAll();

      // Use Super/Win+Space on Linux (Alt+Space is bound to the GNOME window menu)
      // and Alt/Option+Space on Windows and macOS.
      final keyModifiers = Platform.isLinux
          ? [HotKeyModifier.meta]
          : [HotKeyModifier.alt];

      _registeredHotKey = HotKey(
        key: PhysicalKeyboardKey.space,
        modifiers: keyModifiers,
        scope: HotKeyScope.system,
      );

      await hotKeyManager.register(
        _registeredHotKey!,
        keyDownHandler: (hotKey) async {
          await onTrigger();
        },
      );
    } catch (e) {
      debugPrint('Global hotkey registration warning: $e');
    }
  }

  /// Ensures a matching `.desktop` entry exists so Wayland's GlobalShortcuts
  /// portal can verify the GTK application ID (`com.tracetask.tracetask`).
  Future<void> _ensureLinuxDesktopEntry() async {
    try {
      final home = Platform.environment['HOME'];
      if (home == null || home.isEmpty) return;

      final dataHome = Platform.environment['XDG_DATA_HOME'];
      final baseDataDir = (dataHome != null && dataHome.isNotEmpty)
          ? dataHome
          : p.join(home, '.local', 'share');
      final appsDir = Directory(p.join(baseDataDir, 'applications'));
      final desktopFile = File(p.join(appsDir.path, '$_linuxAppId.desktop'));

      if (desktopFile.existsSync() && !_needsDesktopExecUpdate(desktopFile)) {
        return;
      }

      if (!appsDir.existsSync()) {
        appsDir.createSync(recursive: true);
      }

      final exePath = Platform.resolvedExecutable;
      final exeDir = p.dirname(exePath);
      final bundledIcon = File(
        p.join(exeDir, 'data', 'flutter_assets', 'assets', 'app_icon.png'),
      );
      final iconValue =
          bundledIcon.existsSync() ? bundledIcon.path : _linuxAppId;

      final contents = '''[Desktop Entry]
Version=1.0
Type=Application
Name=TraceTask
GenericName=Task Tracker
Comment=Minimalist, distraction-free desktop task tracker
Exec="$exePath"
Icon=$iconValue
Terminal=false
Categories=Utility;Office;Productivity;
StartupWMClass=$_linuxAppId
Keywords=task;todo;track;notes;tack;
StartupNotify=true
''';

      await desktopFile.writeAsString(contents);
    } catch (e) {
      debugPrint('Linux desktop entry setup warning: $e');
    }
  }

  bool _needsDesktopExecUpdate(File desktopFile) {
    try {
      for (final line in desktopFile.readAsLinesSync()) {
        final trimmed = line.trim();
        if (trimmed.startsWith('Exec=')) {
          var execValue = trimmed.substring(5).trim();
          if (execValue.startsWith('"') && execValue.endsWith('"') && execValue.length >= 2) {
            execValue = execValue.substring(1, execValue.length - 1);
          }
          // Refresh if pointing to a stale absolute binary path that no longer exists.
          if (execValue.startsWith('/') && !File(execValue).existsSync()) {
            return true;
          }
          return false;
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> dispose() async {
    try {
      await hotKeyManager.unregisterAll();
    } catch (_) {}
  }
}
