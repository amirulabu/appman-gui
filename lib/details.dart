import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'catalog.dart';
import 'desktop.dart';
import 'operation.dart';
import 'presentation.dart';

class Details extends StatefulWidget {
  final Package initial;
  final Catalog catalog;
  final String cli;
  final Future<Package?> Function() refresh;
  const Details({
    super.key,
    required this.initial,
    required this.catalog,
    required this.cli,
    required this.refresh,
  });
  @override
  State<Details> createState() => _DetailsState();
}

class _DetailsState extends State<Details> {
  late Future<bool> launchable = Desktop.canLaunch(widget.initial.id);
  late Package app = widget.initial;
  late Future<String> about = widget.catalog.about(app.id);
  bool removed = false;
  void message(Object e) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> change() async {
    final remove = app.installed;
    final action = remove ? 'Uninstall' : 'Install';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$action ${titleOf(app.id)}?'),
        content: Text(
          remove
              ? 'This will remove ${app.id} (${app.size}) using ${widget.cli}.'
              : '${widget.cli} will run the installation script for ${app.id}. Only install software from sources you trust.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => Operation(widget.cli, app.id, remove, () async {
        final next = await widget.refresh();
        final changed = (next?.installed ?? false) != remove;
        if (mounted && changed) {
          setState(() {
            removed = next == null;
            if (next != null) {
              app = next;
              launchable = Desktop.canLaunch(app.id);
              about = widget.catalog.about(app.id);
            }
          });
        }
        return changed;
      }),
    );
    if (mounted && removed) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final metadata = {
      'Package': app.id,
      'Format': 'AppImage',
      'Source': app.source.isEmpty ? 'AM catalog' : app.source,
      if (app.installed) 'Version': app.version,
      if (app.installed) 'Disk usage': app.size,
      'Manager': widget.cli.split('/').last,
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Application details',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 910),
          child: ListView(
            padding: const EdgeInsets.all(30),
            children: [
              Row(
                children: [
                  AppIcon(app.id, size: 88),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titleOf(app.id),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          app.installed ? 'Installed' : 'Available',
                          style: TextStyle(
                            color: c.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  if (app.installed)
                    FutureBuilder<bool>(
                      future: launchable,
                      builder: (_, result) => result.data == true
                          ? FilledButton.icon(
                              onPressed: () async {
                                try {
                                  await Desktop.launch(app.id);
                                } catch (e) {
                                  message(e);
                                }
                              },
                              icon: const Icon(Icons.open_in_new),
                              label: const Text('Open'),
                            )
                          : const SizedBox.shrink(),
                    ),
                  if (app.installed)
                    OutlinedButton(
                      onPressed: change,
                      style: OutlinedButton.styleFrom(foregroundColor: c.error),
                      child: const Text('Uninstall'),
                    )
                  else
                    FilledButton.icon(
                      onPressed: change,
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('Install'),
                    ),
                ],
              ),
              const SizedBox(height: 26),
              if (app.description.isNotEmpty)
                SelectableText(
                  app.description,
                  style: const TextStyle(fontSize: 16, height: 1.55),
                ),
              const SizedBox(height: 24),
              Card(
                elevation: 0,
                color: c.surface,
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      for (final item in metadata.entries)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 135,
                                child: Text(
                                  item.key,
                                  style: TextStyle(color: c.onSurfaceVariant),
                                ),
                              ),
                              Expanded(
                                child: SelectableText(
                                  item.value,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              FutureBuilder(
                future: about,
                builder: (context, result) {
                  if (result.hasError) {
                    return TextButton.icon(
                      onPressed: () =>
                          setState(() => about = widget.catalog.about(app.id)),
                      icon: const Icon(Icons.refresh),
                      label: const Text(
                        'Package information unavailable · Retry',
                      ),
                    );
                  }
                  if (!result.hasData) return const LinearProgressIndicator();
                  final content = result.data!
                      .split('\n')
                      .map((s) => s.trim())
                      .where((s) => !s.startsWith('----'))
                      .join('\n')
                      .trim();
                  final links = RegExp(r'https?://[^\s]+')
                      .allMatches(content)
                      .map((m) => m[0]!)
                      .toSet();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final link in links)
                        TextButton.icon(
                          onPressed: () async {
                            try {
                              if (!await launchUrl(Uri.parse(link))) {
                                message('Could not open link');
                              }
                            } catch (e) {
                              message(e);
                            }
                          },
                          icon: const Icon(Icons.open_in_new, size: 17),
                          label: Text(link),
                        ),
                      if (content.isNotEmpty)
                        ExpansionTile(
                          title: const Text('CLI package information'),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: SelectableText(content),
                            ),
                          ],
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
