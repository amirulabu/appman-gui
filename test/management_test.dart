import 'dart:io';

import 'package:appman_gui/catalog.dart';
import 'package:appman_gui/operation.dart';
import 'package:appman_gui/settings.dart';
import 'package:appman_gui/updates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'release comparison handles upstream tag formats and unknown versions',
    () {
      expect(compareRelease('1.9.1', 'v1.10.0'), 'New release v1.10.0');
      expect(compareRelease('159.0', 'M159.0.0'), 'Up to date');
      expect(compareRelease('2.1', '2.1@2026-12-01'), 'Up to date');
      expect(compareRelease('unknown', 'nightly'), 'Latest release nightly');
    },
  );
  test('only managed unlocked updaters are eligible', () async {
    final root = await Directory.systemTemp.createTemp('ag-lock');
    addTearDown(() => root.delete(recursive: true));
    const app = Package('example', size: '2 MiB');
    final dir = await Directory('${root.path}/example').create();
    Future<UpdateInfo> inspect() => UpdateInfo.inspect(app, root.path);
    expect((await inspect()).eligible, isFalse);
    await File('${dir.path}/AM-updater').create();
    await File('${dir.path}/version').writeAsString(
      'https://github.com/example/app/releases/download/v2/app.AppImage',
    );
    expect((await inspect()).repository, 'example/app');
    await File('${dir.path}/AM-LOCK').create();
    expect((await inspect()).eligible, isFalse);
  });
  test(
    'isolated CLI installs, updates and removes only the requested AppImage',
    () async {
      final dir = await Directory.systemTemp.createTemp('ag-cli');
      addTearDown(() => dir.delete(recursive: true));
      final cli = File('${dir.path}/appman');
      await cli.writeAsString(r'''#!/bin/sh
cd "${0%/*}" || exit 1
case "$*" in
  '-ia sample') echo 1.0 > version ;;
  '-u sample') echo 2.0 > version ;;
  '-R sample') rm version ;;
  '-f') echo " ◆ binary | am | 5 | dynamic-binary | 3 MiB"
        if test -e version; then echo " ◆ sample | am | $(cat version) | appimage | 1 MiB"; fi ;;
  *) exit 5 ;;
esac
''');
      await Process.run('chmod', ['+x', cli.path]);
      final catalog = Catalog(await Preferences(path: cli.path).resolve());
      Future<void> run({bool update = false, bool remove = false}) async {
        final p = await startChange(cli.path, 'sample', remove, update: update);
        await Future.wait([p.stdout.drain<void>(), p.stderr.drain<void>()]);
        expect(await p.exitCode, 0);
      }

      await run();
      expect((await catalog.inventory()).single.version, '1.0');
      await run(update: true);
      expect((await catalog.inventory()).single.version, '2.0');
      await run(remove: true);
      expect(await catalog.inventory(), isEmpty);
    },
  );
}
