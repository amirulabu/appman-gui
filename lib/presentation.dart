import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'catalog.dart';
import 'desktop.dart';

const creative = [
  'krita',
  'blender',
  'inkscape',
  'kdenlive',
  'audacity',
  'gimp',
];
const everyday = [
  'firefox',
  'bitwarden',
  'joplin',
  'vlc',
  'libreoffice',
  'keepassxc',
];
String titleOf(String id) =>
    const {
      'lmstudio': 'LM Studio',
      't3-code': 'T3 Code',
      'opencode-desktop': 'OpenCode Desktop',
      'kdenlive': 'Kdenlive',
      'gimp': 'GIMP',
      'vlc': 'VLC',
      'libreoffice': 'LibreOffice',
      'keepassxc': 'KeePassXC',
      'fastfetch': 'Fastfetch',
      'openshot': 'OpenShot',
      'obs-studio': 'OBS Studio',
    }[id] ??
    id[0].toUpperCase() + id.substring(1);

double bytes(String label) {
  final match = RegExp(
    r'([0-9.,]+)\s*([kmgt]?)',
    caseSensitive: false,
  ).firstMatch(label);
  if (match == null) return 0;
  final power = ' kmgt'.indexOf(match[2]!.toLowerCase());
  return (double.tryParse(match[1]!.replaceAll(',', '.')) ?? 0) *
      (1 << (10 * power));
}

String totalSize(Iterable<Package> apps) {
  final sum = apps.fold(0.0, (s, p) => s + bytes(p.size));
  return sum >= 1 << 30
      ? '${(sum / (1 << 30)).toStringAsFixed(2)} GiB'
      : '${(sum / (1 << 20)).toStringAsFixed(1)} MiB';
}

class AppIcon extends StatelessWidget {
  final String id;
  final double size;
  const AppIcon(this.id, {super.key, this.size = 54});
  static final _paths = <String, Future<String?>>{};
  static Future<String?> _find(String id) async {
    if (id.contains('/')) return null;
    final local = await Desktop.icon(id);
    if (local != null) return local;
    for (final path in [
      '/usr/share/icons/Papirus/64x64/apps/$id.svg',
      '/usr/share/pixmaps/$id.png',
    ]) {
      if (await File(path).exists()) return path;
    }
    return null;
  }

  static void invalidate() => _paths.clear();
  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Container(
        width: size * .88,
        height: size * .88,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .23),
          color: const [
            Color(0xff3561bf),
            Color(0xff076e70),
            Color(0xff7852b1),
            Color(0xffad4857),
            Color(0xff386485),
          ][id.hashCode % 5],
        ),
        child: Text(
          id.substring(0, id.length > 1 ? 2 : 1).toUpperCase(),
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: size * .34,
          ),
        ),
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: FutureBuilder(
        future: _paths.putIfAbsent(id, () => _find(id)),
        builder: (context, result) {
          final path = result.data;
          if (path == null) return fallback;
          if (path.endsWith('.svg')) {
            return SvgPicture.file(
              File(path),
              errorBuilder: (_, _, _) => fallback,
            );
          }
          return Image.file(
            File(path),
            cacheWidth: 192,
            errorBuilder: (_, _, _) => fallback,
          );
        },
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  final Package app;
  final VoidCallback onTap;
  final bool showDescription;
  const AppCard(
    this.app,
    this.onTap, {
    super.key,
    this.showDescription = false,
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(color: c.outlineVariant.withValues(alpha: .6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                AppIcon(app.id),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              titleOf(app.id),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (app.installed)
                            const Padding(
                              padding: EdgeInsets.only(left: 6),
                              child: Tooltip(
                                message: 'Installed',
                                child: Icon(
                                  Icons.check_circle,
                                  size: 16,
                                  color: Color(0xff24976b),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        app.installed &&
                                (!showDescription || app.description.isEmpty)
                            ? '${app.version}  ·  ${app.size}'
                            : app.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.35,
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LoadingGrid extends StatelessWidget {
  const LoadingGrid({super.key});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    Widget block(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: c.onSurface.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(9),
      ),
    );
    return Semantics(
      label: 'Loading applications',
      liveRegion: true,
      excludeSemantics: true,
      child: GridView.builder(
        padding: EdgeInsets.symmetric(
          vertical: 32,
          horizontal: width < 900 ? 20 : 38,
        ),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: width >= 990
              ? 3
              : width >= 680
              ? 2
              : 1,
          mainAxisExtent: 110,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
        ),
        itemCount: 12,
        itemBuilder: (_, _) => Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Row(
            children: [
              block(50, 50),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    block(110, 16),
                    const SizedBox(height: 10),
                    block(double.infinity, 11),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
