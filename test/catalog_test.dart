import 'dart:async';
import 'dart:io';

import 'package:appman_gui/catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late File executable;
  late File cache;
  late File calls;
  late Zone originalZone;

  setUp(() async {
    originalZone = Zone.current;
    directory = await Directory.systemTemp.createTemp('catalog-test-');
    executable = File('${directory.path}/appman');
    cache = File('${directory.path}/catalog.txt');
    calls = File('${directory.path}/calls');
    await executable.writeAsString(r'''#!/bin/sh
cd "${0%/*}" || exit 1
printf '%s\n' "$*" >> calls
case "$*" in
  '-l --appimages') cat list ;;
  '-f') cat inventory ;;
  '-a image-one') printf '\033[32mFirst line\033[0m\nSecond line\n' ;;
  *) printf '\033[31mUnknown package\033[0m\n' >&2; exit 2 ;;
esac
''');
    final chmod = await Process.run('chmod', ['+x', executable.path]);
    expect(chmod.exitCode, 0);
  });

  tearDown(() => directory.delete(recursive: true));

  Catalog catalog() => IOOverrides.runZoned(
    () => Catalog(executable.path),
    createFile: (path) => path.endsWith('/appman-gui/catalog.txt')
        ? cache
        : originalZone.run(() => File(path)),
  );

  test('lists only AppImages and joins wrapped descriptions', () async {
    final listing = File('${directory.path}/list');
    await listing.writeAsString('''
 YOU HAVE INSTALLED 1 PROGRAMS OUT OF 10 AVAILABLE
 ◆ installed-cli 2.0
 ◆ other : A line outside the list.

 LIST OF THE 2 APPIMAGES AVAILABLE IN THE "AM" DATABASE:

 ◆ image-one : Short description.
 ◆ \x1b[32mimage-one\x1b[0m : First line of the description
   continues here: with punctuation.

 ◆ image-two : Another app.
-----------------------------------------------------------------------------
 2 AppImages available in the "AM" database
 ◆ other : A line outside the list.
''');
    final firstCatalog = catalog();
    final packages = await firstCatalog.load();

    expect(packages.map((package) => package.id), ['image-one', 'image-two']);
    expect(
      packages.first.description,
      'First line of the description continues here: with punctuation.',
    );
    expect(packages.first.installed, isFalse);

    await listing.writeAsString('''
 LIST OF THE 1 APPIMAGE AVAILABLE IN THE "AM" DATABASE:
 ◆ image-new : New entry.
-----------------------------------------------------------------------------
''');
    expect(await firstCatalog.load(), same(packages));
    final secondCatalog = catalog();
    expect((await secondCatalog.load()).first.id, 'image-one');
    expect((await secondCatalog.load(refresh: true)).single.id, 'image-new');
    expect(await calls.readAsLines(), ['-l --appimages', '-l --appimages']);
  });

  test('filters installed rows by type with or without a DB column', () async {
    await File('${directory.path}/inventory').writeAsString('''
 - APPNAME | DB | VERSION | TYPE | SIZE
 ◆ \x1b[33mimage-one**\x1b[0m | am | 1.2 🔒 | appimage🔒* | 12.4 MiB
 ◆ cli | am | 4.0 | static-binary | 2 MiB
 ◆ bundle | am | 1 | appbundle | 3 MiB

 - APPNAME | VERSION | TYPE | SIZE
 ◆ image-two | | appimage | 20 MiB
 ◆ runner | 1 | runimage | 25 MiB
 ◆ image-one: the repository is archived
''');
    final packages = await catalog().inventory();
    expect(packages.map((package) => package.id), ['image-one', 'image-two']);
    expect(packages.first.version, '1.2');
    expect(packages.first.size, '12.4 MiB');
    expect(packages.first.source, 'am');
    expect(packages.first.installed, isTrue);
    expect(packages.last.version, isEmpty);
    expect(packages.last.source, isEmpty);
    expect(await calls.readAsLines(), ['-f']);
  });

  test('strips ANSI from about output and reports command failures', () async {
    final instance = catalog();
    expect(await instance.about('image-one'), 'First line\nSecond line');
    await expectLater(
      instance.about('missing'),
      throwsA(
        isA<ProcessException>()
            .having((error) => error.errorCode, 'exit code', 2)
            .having((error) => error.message, 'message', 'Unknown package'),
      ),
    );
  });

  test('can retry after AppMan returns an invalid list', () async {
    final listing = File('${directory.path}/list');
    final instance = catalog();
    await listing.writeAsString('Database unavailable.');
    await expectLater(instance.load(), throwsFormatException);
    expect(await cache.exists(), isFalse);

    await listing.writeAsString('''
 LIST OF THE 0 APPIMAGES AVAILABLE IN THE "AM" DATABASE:
-----------------------------------------------------------------------------
''');
    expect(await instance.load(), isEmpty);
  });
}
