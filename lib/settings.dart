import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'catalog.dart';

final preferences = ValueNotifier(const Preferences());

class Preferences {
  const Preferences({
    this.mode = ThemeMode.system,
    this.manager = 'Auto',
    this.path = '',
  });
  final ThemeMode mode;
  final String manager, path;
  static File get file => File(
    '${Platform.environment['XDG_CONFIG_HOME'] ?? "${Platform.environment['HOME']}/.config"}/appman-gui/settings.json',
  );
  static Future<Preferences> read() async {
    try {
      final data = jsonDecode(await file.readAsString());
      return Preferences(
        mode: ThemeMode.values.byName(data['mode']),
        manager: data['manager'],
        path: data['path'],
      );
    } catch (_) {
      return const Preferences();
    }
  }

  Future<void> save() async {
    await file.parent.create(recursive: true);
    await file.writeAsString(
      jsonEncode({'mode': mode.name, 'manager': manager, 'path': path}),
    );
    preferences.value = this;
  }

  Future<String> resolve() async {
    if (path.isNotEmpty) {
      if (!path.startsWith('/') ||
          !await File(path).exists() ||
          (await File(path).stat()).mode & 73 == 0) {
        throw const FormatException(
          'Choose an executable using its absolute path.',
        );
      }
      return path;
    }
    return Catalog.detect(manager);
  }
}

class Settings extends StatefulWidget {
  final String cli;
  final Catalog? catalog;
  const Settings(this.cli, this.catalog, {super.key});
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  late final path = TextEditingController(text: preferences.value.path);
  ThemeMode mode = preferences.value.mode;
  String manager = preferences.value.manager;
  String status = '';
  bool saving = false;
  late final version = widget.catalog?.version();
  @override
  void dispose() {
    path.dispose();
    super.dispose();
  }

  Future<void> apply({bool refresh = false, bool clear = false}) async {
    setState(() => saving = true);
    try {
      final next = Preferences(
        mode: mode,
        manager: manager,
        path: path.text.trim(),
      );
      if (next.path.isNotEmpty || next.manager != 'Auto') {
        await next.resolve();
      }
      if (clear) await Catalog.clearCache();
      await next.save();
      if (mounted) Navigator.pop(context, refresh);
    } catch (e) {
      if (mounted) {
        setState(() {
          status = e.toString();
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.all(26),
          children: [
            const Text(
              'Appearance',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            SegmentedButton<ThemeMode>(
              segments: [
                for (final m in ThemeMode.values)
                  ButtonSegment(
                    value: m,
                    label: Text(m.name[0].toUpperCase() + m.name.substring(1)),
                  ),
              ],
              selected: {mode},
              onSelectionChanged: (s) => setState(() => mode = s.first),
            ),
            const SizedBox(height: 28),
            const Text(
              'Package manager',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: [
                for (final m in ['Auto', 'appman', 'am', 'Bundled'])
                  ButtonSegment(value: m, label: Text(m)),
              ],
              selected: {manager},
              onSelectionChanged: (s) => setState(() {
                manager = s.first;
                path.clear();
              }),
            ),
            const SizedBox(height: 10),
            const Text(
              'Auto tries installed AppMan, installed AM, then bundled AppMan. The bundled copy shares your AppMan configuration and defaults to ~/Applications.',
            ),
            const SizedBox(height: 18),
            TextField(
              controller: path,
              decoration: const InputDecoration(
                labelText: 'Executable override',
                hintText: '/absolute/path/to/appman',
                helperText: 'Leave blank to use the selected manager.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 18),
            FutureBuilder(
              future: version,
              builder: (_, snap) => SelectableText(
                widget.cli.isEmpty
                    ? 'No manager detected'
                    : 'Active CLI  ·  ${widget.cli == Catalog.bundledPath ? "Bundled AppMan" : widget.cli}\nVersion  ·  ${snap.data ?? (snap.hasError ? "Unavailable" : "…")}',
              ),
            ),
            const Divider(height: 36),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: saving
                      ? null
                      : () => apply(refresh: true, clear: true),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Clear cache and reload'),
                ),
                FilledButton(
                  onPressed: saving ? null : () => apply(),
                  child: const Text('Save changes'),
                ),
              ],
            ),
            if (status.isNotEmpty)
              Text(
                status,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    ),
  );
}
