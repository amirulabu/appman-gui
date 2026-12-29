import 'dart:convert';
import 'dart:io';

/// Resolves and opens Linux desktop entries for AppMan package IDs.
class Desktop {
  static const _iconExtensions = ['.png', '.svg', '.xpm'];
  static final _entryEscape = RegExp(r'\\([sntr\\])');
  static const _escapedCharacters = {
    's': ' ',
    'n': '\n',
    't': '\t',
    'r': '\r',
    r'\': r'\',
  };

  static Future<String?> icon(String id) async {
    final entry = await _entry(id);
    if (entry == null) return null;

    String? name;
    try {
      var inDesktopEntry = false;
      await for (final line
          in entry
              .openRead()
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        final key = line.trim();
        if (key.startsWith('[') && key.endsWith(']')) {
          if (inDesktopEntry) break;
          inDesktopEntry = key == '[Desktop Entry]';
        } else if (inDesktopEntry && key.startsWith('Icon=')) {
          name = key
              .substring(5)
              .trim()
              .replaceAllMapped(
                _entryEscape,
                (match) => _escapedCharacters[match[1]]!,
              );
          break;
        }
      }
    } on FileSystemException {
      return null;
    }

    if (name == null || name.isEmpty) return null;
    if (name.startsWith('/')) return _existingIcon(name);
    if (name.contains('/') || name == '.' || name == '..') return null;

    final home = Platform.environment['HOME'];
    final iconRoots = [
      if (home != null && home.startsWith('/')) '$home/.icons',
      for (final root in _dataRoots) '$root/icons',
    ];
    for (final root in iconRoots) {
      final theme = Directory('$root/hicolor');
      for (final size in ['48x48', 'scalable']) {
        final path = await _existingIcon('${theme.path}/$size/apps/$name');
        if (path != null) return path;
      }
      if (!await theme.exists()) continue;
      final sizes = await theme
          .list()
          .where((entry) => entry is Directory)
          .toList();
      sizes.sort((a, b) => a.path.compareTo(b.path));
      for (final size in sizes) {
        final path = await _existingIcon('${size.path}/apps/$name');
        if (path != null) return path;
      }
    }
    for (final root in [
      ...iconRoots,
      for (final root in _dataRoots) '$root/pixmaps',
    ]) {
      final path = await _existingIcon('$root/$name');
      if (path != null) return path;
    }
    return null;
  }

  static Future<bool> canLaunch(String id) async => await _entry(id) != null;

  static Future<void> launch(String id) async {
    final entry = await _entry(id);
    if (entry == null) {
      throw StateError('No desktop entry found for $id');
    }

    // GIO handles Exec quoting, field codes, and desktop activation.
    final result = await Process.run('gio', ['launch', entry.path]);
    if (result.exitCode != 0) {
      throw ProcessException(
        'gio',
        ['launch', entry.path],
        result.stderr.toString().trim(),
        result.exitCode,
      );
    }
  }

  static Iterable<String> get _dataRoots sync* {
    final environment = Platform.environment;
    final dataHome = environment['XDG_DATA_HOME'];
    final home = environment['HOME'];
    if (dataHome != null && dataHome.startsWith('/')) {
      yield dataHome;
    } else if (home != null && home.startsWith('/')) {
      yield '$home/.local/share';
    }

    final dataDirs = environment['XDG_DATA_DIRS'];
    yield* (dataDirs == null || dataDirs.isEmpty
            ? '/usr/local/share:/usr/share'
            : dataDirs)
        .split(':')
        .where((directory) => directory.startsWith('/'));
  }

  static Future<File?> _entry(String id) async {
    if (id.isEmpty || id.contains('/') || id.contains('\u0000')) return null;
    final names = id.endsWith('.desktop')
        ? [id]
        : ['$id-AM.desktop', 'appii-$id.desktop', '$id.desktop'];
    for (final root in _dataRoots) {
      for (final name in names) {
        final file = File('$root/applications/$name');
        if (await file.exists()) return file;
      }
    }
    return null;
  }

  static Future<String?> _existingIcon(String path) async {
    if (await File(path).exists()) return path;
    if (_iconExtensions.any(path.endsWith)) return null;
    for (final extension in _iconExtensions) {
      final candidate = '$path$extension';
      if (await File(candidate).exists()) return candidate;
    }
    return null;
  }
}
