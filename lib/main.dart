import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'catalog.dart';
import 'details.dart';
import 'presentation.dart';
import 'settings.dart';
import 'updates.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  preferences.value = await Preferences.read();
  runApp(const Store());
}

class Store extends StatelessWidget {
  final Catalog? backend;
  const Store({super.key, this.backend});
  ThemeData theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final colors =
        ColorScheme.fromSeed(
          seedColor: const Color(0xff2563eb),
          brightness: brightness,
        ).copyWith(
          primary: dark ? const Color(0xffabc7ff) : const Color(0xff205bd4),
          surface: dark ? const Color(0xff24262b) : Colors.white,
        );
    return ThemeData(
      colorScheme: colors,
      scaffoldBackgroundColor: dark
          ? const Color(0xff191b20)
          : const Color(0xfff6f7fa),
      fontFamily: 'Noto Sans',
      splashFactory: NoSplash.splashFactory,
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: preferences,
    builder: (_, prefs, _) => MaterialApp(
      themeMode: prefs.mode,
      debugShowCheckedModeBanner: false,
      title: 'AppMan',
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      builder: (context, child) => Column(
        children: [
          Expanded(child: child!),
          Material(
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xff382f20)
                : const Color(0xfffff4d9),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xffffd282)
                          : const Color(0xff885000),
                    ),
                    const SizedBox(width: 8),
                    const Flexible(
                      child: Text(
                        'Use all applications at your own risk. Only install software from sources you trust.',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      home: Home(backend),
    ),
  );
}

class Home extends StatefulWidget {
  final Catalog? backend;
  const Home(this.backend, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final search = TextEditingController();
  final focus = FocusNode();
  Catalog? catalog;
  String cli = '', query = '', error = '';
  bool installed = false, loading = false, biggest = false, reverse = false;
  List<String> randomPicks = [];
  void reroll() {
    final previous = randomPicks.toSet();
    final fresh = available.keys.where((id) => !previous.contains(id)).toList()
      ..shuffle();
    final rest = previous.where(available.containsKey).toList()..shuffle();
    randomPicks = fresh.followedBy(rest).take(6).toList();
  }

  Map<String, Package> available = {}, local = {};
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> inventory() async {
    final apps = await catalog!.inventory();
    if (mounted) {
      setState(() {
        AppIcon.invalidate();
        local = {for (final p in apps) p.id: p};
      });
    }
  }

  Future<void> load({bool refresh = false}) async {
    if (loading) return;
    setState(() {
      loading = true;
      error = '';
    });
    try {
      cli = widget.backend == null
          ? await preferences.value.resolve()
          : 'appman';
      catalog = widget.backend ?? Catalog(cli);
      // The first AppMan command initializes shared configuration and databases.
      if (cli == Catalog.bundledPath) await inventory();
      await Future.wait([
        if (cli != Catalog.bundledPath) inventory(),
        () async {
          final items = await catalog!.load(refresh: refresh);
          if (mounted) {
            setState(() {
              available = {for (final p in items) p.id: p};
              if (randomPicks.isEmpty ||
                  refresh ||
                  !randomPicks.every(available.containsKey)) {
                reroll();
              }
            });
          }
        }(),
      ]);
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Package getApp(String id) {
    final current = local[id];
    if (current == null) return available[id]!;
    return Package(
      id,
      description: available[id]?.description ?? current.description,
      version: current.version,
      size: current.size,
      source: current.source,
    );
  }

  void open(String id) {
    if (catalog == null) return;
    focus.unfocus();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Details(
          initial: getApp(id),
          catalog: catalog!,
          cli: cli,
          refresh: () async {
            await inventory();
            return local.containsKey(id) ? getApp(id) : available[id];
          },
        ),
      ),
    );
  }

  Future<void> settings() async {
    final refresh = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => Settings(cli, catalog)),
    );
    if (refresh == null || !mounted) return;
    setState(() {
      local = {};
      available = {};
      randomPicks = [];
      catalog = null;
      cli = '';
    });
    await load(refresh: refresh);
  }

  Future<void> updates() async {
    if (catalog == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => Updates(cli, catalog!)),
    );
    if (mounted) await load();
  }

  void changeTab(bool value) {
    search.clear();
    focus.unfocus();
    setState(() {
      installed = value;
      query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 900;
    Widget tab(bool value, String label, IconData icon) {
      final active = value == installed;
      return TextButton.icon(
        onPressed: () => changeTab(value),
        style: TextButton.styleFrom(
          foregroundColor: active ? c.primary : c.onSurfaceVariant,
          backgroundColor: active ? c.primary.withValues(alpha: .1) : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        ),
        icon: Icon(icon, size: 20),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      );
    }

    final searchBox = TextField(
      controller: search,
      focusNode: focus,
      onChanged: (s) => setState(() => query = s.trim().toLowerCase()),
      decoration: InputDecoration(
        filled: true,
        fillColor: Theme.of(context).scaffoldBackgroundColor,
        isDense: true,
        hintText: compact
            ? 'Search'
            : installed
            ? 'Search installed apps'
            : 'Search applications',
        prefixIcon: const Icon(Icons.search, size: 22),
        suffixIcon: search.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear',
                onPressed: () => changeTab(installed),
                icon: const Icon(Icons.close, size: 18),
              )
            : compact
            ? null
            : const Padding(padding: EdgeInsets.all(14), child: Text('Ctrl K')),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c.primary),
        ),
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
          focus.requestFocus();
          search.selection = TextSelection(
            baseOffset: 0,
            extentOffset: search.text.length,
          );
        },
        const SingleActivator(LogicalKeyboardKey.f5): () => load(refresh: true),
        const SingleActivator(LogicalKeyboardKey.comma, control: true): () {
          if (!loading) settings();
        },
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            changeTab(installed),
      },
      child: Scaffold(
        body: Column(
          children: [
            Material(
              color: c.surface,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 10 : 26,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    if (!compact) ...[
                      Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xff2563eb),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Text(
                          'AG',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'AppMan',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.6,
                        ),
                      ),
                      const SizedBox(width: 32),
                    ],
                    tab(false, 'Explore', Icons.explore_outlined),
                    const SizedBox(width: 5),
                    tab(true, 'Installed', Icons.inventory_2_outlined),
                    if (compact)
                      IconButton(
                        tooltip: 'Updates',
                        onPressed: loading || catalog == null ? null : updates,
                        icon: const Icon(Icons.system_update_alt),
                      )
                    else
                      TextButton.icon(
                        onPressed: loading || catalog == null ? null : updates,
                        icon: const Icon(Icons.system_update_alt, size: 20),
                        label: const Text('Updates'),
                      ),
                    const SizedBox(width: 12),
                    if (width < 720)
                      const Spacer()
                    else
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: searchBox,
                          ),
                        ),
                      ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Refresh catalog and installed apps',
                      onPressed: loading ? null : () => load(refresh: true),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    IconButton(
                      tooltip: 'Settings',
                      onPressed: loading ? null : settings,
                      icon: const Icon(Icons.settings_outlined),
                    ),
                  ],
                ),
              ),
            ),
            if (width < 720)
              Material(
                color: c.surface,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: searchBox,
                ),
              ),
            if (loading)
              const LinearProgressIndicator(minHeight: 2)
            else
              Divider(height: 1, color: c.outlineVariant),
            if (error.isNotEmpty)
              MaterialBanner(
                content: Text(
                  error,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                actions: [
                  TextButton(
                    onPressed: () => load(refresh: true),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1192),
                  child:
                      loading && (installed ? local.isEmpty : available.isEmpty)
                      ? const LoadingGrid()
                      : body(width),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget body(double width) {
    final c = Theme.of(context).colorScheme;
    final picks = !installed && query.isEmpty;
    final pad = width < 900 ? 20.0 : 38.0;
    final ids = (installed ? local.keys : available.keys)
        .where(
          (id) =>
              query.isEmpty ||
              id.toLowerCase().contains(query) ||
              (available[id]?.description ?? '').toLowerCase().contains(query),
        )
        .toList();
    if (installed && biggest) {
      ids.sort(
        (a, b) => bytes(local[b]!.size).compareTo(bytes(local[a]!.size)),
      );
    } else {
      ids.sort((a, b) => reverse ? b.compareTo(a) : a.compareTo(b));
    }
    if (query.isNotEmpty) {
      ids.sort((a, b) {
        int rank(String id) => id == query
            ? 0
            : id.startsWith(query)
            ? 1
            : id.contains(query)
            ? 2
            : 3;
        final priority = rank(a).compareTo(rank(b));
        return priority == 0 ? a.compareTo(b) : priority;
      });
    }
    Widget heading(String title, {Widget? trailing}) => SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(top: 28, bottom: 14),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
    Widget grid(List<String> keys, {bool random = false}) => SliverGrid.builder(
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
      itemCount: keys.length,
      itemBuilder: (_, i) => AppCard(
        getApp(keys[i]),
        () => open(keys[i]),
        showDescription: random,
        key: random ? ValueKey("pick-${keys[i]}") : null,
      ),
    );
    final sort = PopupMenuButton<String>(
      tooltip: 'Sort apps',
      onSelected: (s) => setState(() {
        biggest = s == 'Size';
        reverse = s == 'Z–A';
      }),
      itemBuilder: (_) => [
        for (final label in ['A–Z', 'Z–A', if (installed) 'Size'])
          PopupMenuItem(value: label, child: Text(label)),
      ],
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            const Icon(Icons.sort_rounded, size: 18),
            const SizedBox(width: 8),
            Text(
              installed && biggest
                  ? 'Size'
                  : reverse
                  ? 'Z–A'
                  : 'A–Z',
            ),
            const Icon(Icons.expand_more, size: 18),
          ],
        ),
      ),
    );
    return CustomScrollView(
      key: ValueKey((installed, query)),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 32, pad, 40),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Text(
                  query.isNotEmpty
                      ? 'Search results'
                      : installed
                      ? 'Installed'
                      : 'Explore',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 32,
                    letterSpacing: -1,
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Text(
                  loading && ids.isEmpty
                      ? 'Reading applications…'
                      : query.isNotEmpty
                      ? '${ids.length} matches for “${search.text.trim()}”'
                      : installed
                      ? '${ids.length} AppImages  ·  ${totalSize(local.values)} on disk'
                      : 'Discover AppImages from the AM catalog',
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 15),
                ),
              ),
              if (picks && randomPicks.isNotEmpty) ...[
                heading(
                  'Random picks',
                  trailing: TextButton.icon(
                    onPressed: available.length > 1
                        ? () => setState(reroll)
                        : null,
                    icon: const Icon(Icons.shuffle_rounded, size: 19),
                    label: const Text('Reroll'),
                  ),
                ),
                grid(randomPicks, random: true),
              ],
              if (picks)
                for (final section in {
                  'Creative tools': creative,
                  'Everyday essentials': everyday,
                }.entries)
                  if (section.value.any(available.containsKey)) ...[
                    heading(section.key),
                    grid(section.value.where(available.containsKey).toList()),
                  ],
              if (ids.isNotEmpty) ...[
                heading(
                  picks
                      ? 'All applications (${ids.length})'
                      : installed
                      ? 'Your apps'
                      : 'Applications',
                  trailing: query.isEmpty ? sort : null,
                ),
                grid(ids),
              ] else if (!loading)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(50),
                    child: Center(
                      child: Text(
                        query.isNotEmpty
                            ? 'No matches. Try another name or keyword.'
                            : installed
                            ? 'No managed AppImages found.'
                            : 'No catalog available.',
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
