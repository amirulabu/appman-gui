import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'catalog.dart';
import 'operation.dart';
import 'presentation.dart';

class UpdateInfo {
  final Package app;
  final bool eligible;
  final String status;
  final String? repository;
  const UpdateInfo(this.app, this.eligible, this.status, [this.repository]);

  static Future<UpdateInfo> inspect(
    Package app,
    String root, {
    bool system = false,
  }) async {
    if (app.locked) return UpdateInfo(app, false, 'Updates locked');
    for (final base in [root, if (system) '/opt']) {
      final dir = '$base/${app.id}';
      if (await File('$dir/AM-LOCK').exists()) {
        return UpdateInfo(app, false, 'Updates locked');
      }
      if (!await File('$dir/AM-updater').exists()) continue;
      String? repo;
      try {
        final url = Uri.parse(
          (await File('$dir/version').readAsString()).trim(),
        );
        final parts = url.pathSegments;
        if (url.host == 'github.com' &&
            parts.length >= 5 &&
            parts[2] == 'releases' &&
            parts[3] == 'download') {
          repo = '${parts[0]}/${parts[1]}';
        }
      } catch (_) {}
      return UpdateInfo(app, true, 'Check with CLI', repo);
    }
    return UpdateInfo(app, false, 'No managed updater found');
  }

  Future<String> check(HttpClient client) async {
    if (repository == null) return status;
    try {
      final req = await client.getUrl(
        Uri.https('api.github.com', '/repos/$repository/releases/latest'),
      );
      req.headers.set('User-Agent', 'AppMan-GUI');
      final response = await req.close();
      final body = await utf8.decoder.bind(response).join();
      if (response.statusCode != 200) return 'Check unavailable';
      final tag = jsonDecode(body)['tag_name'] as String;
      return compareRelease(app.version, tag);
    } catch (_) {
      return 'Check unavailable';
    }
  }
}

String compareRelease(String current, String tag) {
  List<int>? parse(String s) {
    final m = RegExp(r'^[vVM]?(\d+(?:\.\d+)+)(?:@.*)?$').firstMatch(s);
    return m?[1]?.split('.').map(int.parse).toList();
  }

  final a = parse(current), b = parse(tag);
  if (a == null || b == null) return 'Latest release $tag';
  for (int i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x < y) return 'New release $tag';
    if (x > y) return 'Installed version is newer';
  }
  return 'Up to date';
}

class Updates extends StatefulWidget {
  final String cli;
  final Catalog catalog;
  const Updates(this.cli, this.catalog, {super.key});
  @override
  State<Updates> createState() => _UpdatesState();
}

class _UpdatesState extends State<Updates> {
  List<UpdateInfo> items = [];
  Map<String, String> results = {};
  String error = '';
  bool busy = true;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      error = '';
      results = {};
    });
    try {
      final env = Platform.environment;
      String root = "${env['HOME']}/Applications";
      try {
        root = (await File(
          "${env['XDG_CONFIG_HOME'] ?? "${env['HOME']}/.config"}/appman/appman-config",
        ).readAsLines()).first.trim();
      } catch (_) {}
      if (!root.startsWith('/')) root = "${env['HOME']}/$root";
      final apps = await widget.catalog.inventory();
      items = await Future.wait(
        apps.map(
          (p) =>
              UpdateInfo.inspect(p, root, system: widget.cli.endsWith('/am')),
        ),
      );
    } catch (e) {
      error = e.toString();
      items = [];
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> check() async {
    setState(() => busy = true);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      await Future.wait(
        items.map((item) async {
          results[item.app.id] = await item
              .check(client)
              .timeout(
                const Duration(seconds: 15),
                onTimeout: () => 'Check unavailable',
              );
        }),
      );
    } finally {
      client.close(force: true);
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> update(List<String> ids) async {
    if (ids.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Check and apply updates?'),
        content: SingleChildScrollView(
          child: Text(
            'The CLI will check these AppImages and install any available updates. Close running apps first.\n\n${ids.join(", ")}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Update'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => Operation(widget.cli, 'AppImages', false, () async {
        await load();
        return error.isEmpty &&
            ids.every((id) => items.any((i) => i.app.id == id));
      }, updates: ids),
    );
  }

  @override
  Widget build(BuildContext context) {
    final eligible = items
        .where((i) => i.eligible)
        .map((i) => i.app.id)
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Updates'),
        actions: [
          IconButton(
            tooltip: 'Refresh inventory',
            onPressed: busy ? null : load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 940),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                '${eligible.length} managed updaters',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Check releases compares supported GitHub projects without installing anything. The CLI checks other sources when you update.',
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: busy || !items.any((i) => i.repository != null)
                        ? null
                        : check,
                    icon: const Icon(Icons.search),
                    label: const Text('Check releases'),
                  ),
                  FilledButton.icon(
                    onPressed: busy || eligible.isEmpty
                        ? null
                        : () => update(eligible),
                    icon: const Icon(Icons.system_update_alt),
                    label: const Text('Update all'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (busy) const LinearProgressIndicator(),
              if (error.isNotEmpty) Text(error),
              if (!busy && items.isEmpty && error.isEmpty)
                const Text('No managed AppImages found.'),
              for (final i in items)
                Card(
                  elevation: 0,
                  color: Theme.of(context).colorScheme.surface,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: AppIcon(i.app.id, size: 44),
                    title: Text(titleOf(i.app.id)),
                    subtitle: Text(
                      '${i.app.version}  ·  ${results[i.app.id] ?? i.status}',
                    ),
                    trailing: i.eligible
                        ? TextButton(
                            onPressed: busy ? null : () => update([i.app.id]),
                            child: const Text('Check and update'),
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
