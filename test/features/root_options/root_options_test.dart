import 'package:fl_clash/features/root_options/root_options_provider.dart';
import 'package:fl_clash/features/root_options/root_options_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:root_options/root_options.dart';

import '../../helpers/test_app.dart';

Map<Object?, Object?> _report({int protocol = 1, bool active = true}) => {
  'protocol': protocol,
  'active': active,
  'version': '0.1.0',
  'hotspot': {'upstream': <Object?>[], 'offload': <Object?>[]},
  'mock': {
    'location': <Object?>['A.b()'],
    'cell': null,
  },
};

ProviderContainer _container(Future<RootModuleStatus?> Function() read) {
  final container = ProviderContainer(
    overrides: [rootModuleReaderProvider.overrideWithValue(read)],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> _pump(
  WidgetTester tester,
  ProviderContainer container,
  Widget child,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(child: child),
    ),
  );
  await tester.pumpAndSettle();
}

final _entry = Consumer(
  builder: (context, ref, _) =>
      Column(children: rootOptionsItems(context, ref)),
);

void main() {
  test('only an active module with a known protocol counts', () {
    expect(RootModuleStatus.fromMap(null), isNull);
    expect(RootModuleStatus.fromMap(_report(active: false)), isNull);
    expect(RootModuleStatus.fromMap(_report(protocol: 2)), isNull);
    final status = RootModuleStatus.fromMap(_report())!;
    expect(status.hotspot.supported, isTrue);
    expect(status.mock.supported, isFalse);
    expect(status.mock['cell'], isNull);
  });

  test('a malformed report never throws or counts as supported', () {
    final status = RootModuleStatus.fromMap({
      ..._report(),
      'version': 7,
      'hotspot': {'upstream': 'yes'},
      'mock': 'all',
    })!;
    expect(status.hotspot.supported, isFalse);
    expect(status.mock.supported, isFalse);
  });

  testWidgets('no menu entry without the module, or when asking it fails', (
    tester,
  ) async {
    await _pump(tester, _container(() async => null), _entry);
    expect(find.text('Root options'), findsNothing);
    await _pump(
      tester,
      _container(() async => throw Exception('refused')),
      _entry,
    );
    expect(find.text('Root options'), findsNothing);
  });

  testWidgets('the entry follows the module on resume', (tester) async {
    RootModuleStatus? status = RootModuleStatus.fromMap(_report());
    await _pump(tester, _container(() async => status), _entry);
    expect(find.text('Root options'), findsOneWidget);

    status = null;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Root options'), findsNothing);
  });

  testWidgets('the page says what is there and what is missing', (
    tester,
  ) async {
    await _pump(
      tester,
      _container(() async => RootModuleStatus.fromMap(_report())),
      const RootOptionsView(),
    );
    expect(find.text('Active · version 0.1.0'), findsOneWidget);
    expect(find.text('Supported by this phone, not built yet'), findsOneWidget);
    expect(find.text('Not supported by this phone'), findsOneWidget);
    expect(find.text('Missing A.b()'), findsOneWidget);
    expect(find.text('No answer'), findsOneWidget);
  });
}
