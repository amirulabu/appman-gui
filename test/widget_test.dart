import 'dart:io';

import 'package:appman_gui/catalog.dart';
import 'package:appman_gui/main.dart';
import 'package:appman_gui/operation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class Fixture extends Catalog {
  Fixture() : super('fake');
  @override
  Future<List<Package>> inventory() async => [
    const Package('local', size: '1.50 GiB', version: '1'),
  ];
  @override
  Future<List<Package>> load({bool refresh = false}) async => [
    const Package('krita', description: 'Painting program'),
    const Package('other'),
  ];
  @override
  Future<String> about(String id) async => 'Package information';
}

class BigFixture extends Fixture {
  @override
  Future<List<Package>> load({bool refresh = false}) async => List.generate(
    18,
    (i) => Package('example$i', description: 'Description $i'),
  );
}

void main() {
  testWidgets(
    'Reroll replaces all six picks and keeps descriptions and warning visible',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 850);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(Store(backend: BigFixture()));
      await tester.pumpAndSettle();
      Set<int> visible() => {
        for (int i = 0; i < 18; i++)
          if (find.byKey(ValueKey('pick-example$i')).evaluate().isNotEmpty) i,
      };
      final first = visible();
      expect(first, hasLength(6));
      for (final i in first) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('pick-example$i')),
            matching: find.text('Description $i'),
          ),
          findsOneWidget,
        );
      }
      await tester.tap(find.text('Reroll'));
      await tester.pumpAndSettle();
      expect(visible(), hasLength(6));
      expect(visible().intersection(first), isEmpty);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -680));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('at your own risk').hitTestable(),
        findsOneWidget,
      );
    },
  );

  testWidgets('Search, inspect, cancel, switch to inventory and confirm size', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(540, 540);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(Store(backend: Fixture()));
    await tester.pumpAndSettle();
    expect(find.text('Random picks'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'painting');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Krita'));
    await tester.pumpAndSettle();
    expect(find.textContaining('at your own risk'), findsOneWidget);
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Installed'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1.50 GiB on disk'), findsOneWidget);
    await tester.tap(find.text('Local'));
    await tester.pumpAndSettle();
    expect(find.text('Uninstall'), findsOneWidget);
  });
  test('PTY passes separate arguments and reads a reply', () async {
    final dir = await Directory.systemTemp.createTemp('ag-');
    addTearDown(() => dir.delete(recursive: true));
    final fake = File('${dir.path}/fake appman');
    await fake.writeAsString(r'''#!/bin/sh
echo "$1 $2"
read -r yn
test "$yn" = yes
''');
    await Process.run('chmod', ['+x', fake.path]);
    for (final remove in [false, true]) {
      final p = await startChange(fake.path, 'test-app', remove);
      p.stdin.writeln('yes');
      final lines = await p.stdout.transform(systemEncoding.decoder).join();
      expect(lines, contains(remove ? '-R test-app' : '-ia test-app'));
      expect(await p.exitCode, 0);
    }
    expect(() => startChange(fake.path, '--help', false), throwsArgumentError);
  });
}
