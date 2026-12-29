import 'dart:convert';
import 'dart:io';

class Package {
  const Package(
    this.id, {
    this.description = '',
    this.version = '',
    this.size = '',
    this.source = '',
    this.locked = false,
  });

  final bool locked;
  final String id;
  final String description;
  final String version;
  final String size;
  final String source;

  bool get installed => size.isNotEmpty;
}

class Catalog {
  Catalog(this._executable) : _cache = _cacheFile();

  final String _executable;
  final File _cache;
  List<Package>? _packages;
  Future<List<Package>>? _loading;

  static final _ansi = RegExp(
    r'\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b\[[0-?]*[ -/]*[@-~]',
  );
  static final _listHeader = RegExp(
    r'^LIST OF THE \d+ APPIMAGES?\b',
    caseSensitive: false,
  );
  static final _listEntry = RegExp(r'^◆\s+([^\s:]+)\s*:\s*(.*)$');
  static final _appImageType = RegExp(
    r'^appimage[🔒*]*$',
    caseSensitive: false,
    unicode: true,
  );

  Future<String> version() async => (await _run(['-v'])).trim();
  static Future<void> clearCache() async {
    final f = _cacheFile();
    if (await f.exists()) await f.delete();
  }

  static String get bundledPath =>
      '${File(Platform.resolvedExecutable).parent.path}/lib/appman-gui/appman';

  static Future<String> detect([String manager = 'Auto']) async {
    if (manager == 'Bundled') {
      if (await File(bundledPath).exists()) return bundledPath;
      throw StateError('Bundled AppMan is available in the packaged AppImage.');
    }
    final result = await Process.run('/bin/sh', [
      '-c',
      switch (manager) {
        'am' => 'command -v am',
        'appman' => 'command -v appman',
        _ => 'command -v appman || command -v am',
      },
    ]);
    if (result.exitCode != 0) {
      if (manager == 'Auto' && await File(bundledPath).exists()) {
        return bundledPath;
      }
      throw StateError(
        manager == 'Auto'
            ? 'No installed or bundled manager found.'
            : 'Could not find $manager on PATH.',
      );
    }
    return File((result.stdout as String).trim()).absolute.path;
  }

  Future<List<Package>> inventory() async {
    final packages = <Package>[];
    for (final line in const LineSplitter().convert(await _run(['-f']))) {
      final row = line.trimLeft();
      if (!row.startsWith('◆ ')) continue;

      final columns = row
          .substring(2)
          .split('|')
          .map((part) => part.trim())
          .toList();
      if (columns.length != 4 && columns.length != 5) continue;

      final versionIndex = columns.length - 3;
      if (!_appImageType.hasMatch(columns[versionIndex + 1])) continue;

      packages.add(
        Package(
          columns.first.replaceFirst(RegExp(r'\*+$'), ''),
          version: columns[versionIndex].replaceFirst(
            RegExp(r'\s*[🔒✓]$', unicode: true),
            '',
          ),
          size: columns.last,
          locked: row.contains('🔒'),
          source: columns.length == 5 ? columns[1] : '',
        ),
      );
    }
    return packages;
  }

  Future<List<Package>> load({bool refresh = false}) async {
    final loading = _loading;
    if (loading != null) {
      if (!refresh) return loading;
      try {
        await loading;
      } on Exception {
        // A refresh can retry a failed load.
      }
      return load(refresh: true);
    }

    if (!refresh && _packages != null) return _packages!;
    final operation = _load(refresh);
    _loading = operation;
    try {
      return _packages = await operation;
    } finally {
      _loading = null;
    }
  }

  Future<String> about(String id) async => (await _run(['-a', id])).trim();

  Future<List<Package>> _load(bool refresh) async {
    if (!refresh) {
      try {
        final cached = await _cache.readAsString();
        final separator = cached.indexOf('\n');
        if (separator != -1 && cached.substring(0, separator) == _cacheKey) {
          final packages = _parseList(cached.substring(separator + 1));
          if (packages != null) return packages;
        }
      } on FileSystemException {
        // A missing or unreadable cache can be rebuilt from AppMan.
      } on FormatException {
        // An interrupted or corrupt cache may contain invalid UTF-8.
      }
    }

    final output = await _run(['-l', '--appimages']);
    final packages = _parseList(output);
    if (packages == null) {
      throw const FormatException('AppMan did not return an AppImage list.');
    }

    try {
      await _cache.parent.create(recursive: true);
      final temporary = await _cache.parent.createTemp('catalog-');
      try {
        final file = File('${temporary.path}/list');
        await file.writeAsString('$_cacheKey\n$output');
        await file.rename(_cache.path);
      } finally {
        await temporary.delete(recursive: true);
      }
    } on FileSystemException {
      // The list is still usable when the cache cannot be written.
    }

    return packages;
  }

  String get _cacheKey =>
      jsonEncode(_executable == bundledPath ? 'bundled-appman' : _executable);

  static File _cacheFile() {
    final environment = Platform.environment;
    final xdg = environment['XDG_CACHE_HOME'];
    final home = environment['HOME'];
    final root = xdg != null && xdg.startsWith('/')
        ? xdg
        : home != null && home.isNotEmpty
        ? '$home/.cache'
        : Directory.systemTemp.path;
    return File('$root/appman-gui/catalog.txt');
  }

  static List<Package>? _parseList(String output) {
    final packages = <String, Package>{};
    final description = StringBuffer();
    var inList = false;
    String? id;

    void finishEntry() {
      final current = id;
      if (current == null) return;
      packages[current] = Package(current, description: description.toString());
      id = null;
      description.clear();
    }

    for (final line in const LineSplitter().convert(output)) {
      final text = line.trim();
      if (!inList) {
        inList = _listHeader.hasMatch(text);
        continue;
      }
      if (text.startsWith('---')) break;
      final entry = _listEntry.firstMatch(text);
      if (entry != null) {
        finishEntry();
        id = entry[1];
        description.write(entry[2]);
      } else if (text.isEmpty || text.startsWith('◆')) {
        finishEntry();
      } else if (id != null && line.startsWith('   ')) {
        if (description.isNotEmpty) description.write(' ');
        description.write(text);
      }
    }
    finishEntry();
    return inList ? List.unmodifiable(packages.values) : null;
  }

  Future<String> _run(List<String> arguments) async {
    final result = await Process.run(
      _executable,
      arguments,
      environment: {'LC_ALL': 'C.UTF-8', 'NO_COLOR': '1', 'TERM': 'dumb'},
      stdoutEncoding: const Utf8Codec(allowMalformed: true),
      stderrEncoding: const Utf8Codec(allowMalformed: true),
    );
    final output = (result.stdout as String).replaceAll(_ansi, '');
    if (result.exitCode != 0) {
      final error = (result.stderr as String).replaceAll(_ansi, '').trim();
      throw ProcessException(
        _executable,
        arguments,
        error.isEmpty ? output.trim() : error,
        result.exitCode,
      );
    }
    return output;
  }
}
