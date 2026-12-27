import 'package:fl_clash/common/ip_details.dart';
import 'package:fl_clash/features/mock_location/mock_location_provider.dart';
import 'package:fl_clash/features/mock_location/mock_location_view.dart';
import 'package:fl_clash/providers/ip_details.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mock_location/mock_location.dart';

import '../../helpers/test_app.dart';

class _FakePlatform implements MockLocation {
  _FakePlatform({this.mode = MockMode.off, this.allowed = true});

  MockMode mode;
  bool allowed;
  MockPoint? custom;
  MockPoint? tunnel;
  MockPoint? picked;
  int resumed = 0;

  @override
  Future<MockStatus> status() async => MockStatus(
    allowed: allowed,
    mode: mode,
    custom: custom,
    state: switch (mode) {
      MockMode.off => MockState.idle,
      MockMode.tunnel when tunnel == null => MockState.waiting,
      _ => MockState.mocking,
    },
  );

  @override
  Future<MockStatus> resume() {
    resumed++;
    return status();
  }

  @override
  Future<MockStatus> setMode(MockMode mode) {
    this.mode = mode;
    return status();
  }

  @override
  Future<MockStatus> setCustom(MockPoint point) {
    custom = point;
    return status();
  }

  @override
  Future<MockStatus> setTunnel(MockPoint? point) {
    tunnel = point;
    return status();
  }

  @override
  Future<MockPoint?> pick({
    required String label,
    required String notReady,
  }) async => picked;

  @override
  Future<void> openDeveloperOptions() async {}
}

class _FakeLookup extends IpDetailsNotifier {
  @override
  Future<IpDetails> build() async => const IpDetails(
    ip: '1.1.1.1',
    countryCode: 'FR',
    latitude: 48.8,
    longitude: 2.3,
  );

  void moveTo(double latitude, double longitude) => state = AsyncData(
    IpDetails(
      ip: '2.2.2.2',
      countryCode: 'JP',
      latitude: latitude,
      longitude: longitude,
    ),
  );

  void look() => state = const AsyncLoading();
}

final _started = NotifierProvider<_Started, bool>(_Started.new);

class _Started extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

ProviderContainer _container(_FakePlatform platform) {
  final container = ProviderContainer(
    overrides: [
      mockLocationPlatformProvider.overrideWithValue(platform),
      ipDetailsProvider.overrideWith(_FakeLookup.new),
      isStartProvider.overrideWith((ref) => ref.watch(_started)),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> _pump(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const TestApp(child: MockLocationView()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  const paris = MockPoint(48.8584, 2.2945);

  test('reads coordinates and full Google Maps links', () {
    for (final text in [
      '48.8584, 2.2945',
      ' 48.8584 2.2945 ',
      'https://www.google.com/maps/@48.8584,2.2945,15z?hl=en',
      'https://www.google.com/maps/place/X/@1.5,2.5,17z/data=!3m1!3d48.8584!4d2.2945',
      'https://www.google.com/maps/search/?api=1&query=48.8584%2C2.2945',
    ]) {
      expect(MockPoint.parse(text), paris, reason: text);
    }
    expect(MockPoint.parse('-33.86,-151.2'), const MockPoint(-33.86, -151.2));
    for (final text in [
      '',
      'Paris',
      '91, 0',
      '0, 181',
      '48.8',
      '100%',
      '1,2,3',
    ]) {
      expect(MockPoint.parse(text), isNull, reason: text);
    }
  });

  test('a malformed status never throws', () {
    final status = MockStatus.fromMap({
      'mode': 7,
      'state': null,
      'latitude': 'x',
      'longitude': double.nan,
    });
    expect(status, const MockStatus());
    expect(MockPoint.of(double.nan, 0), isNull);
  });

  testWidgets('matching the VPN follows it, and ends with it', (tester) async {
    final platform = _FakePlatform(mode: MockMode.tunnel);
    final container = _container(platform);
    container.listen(mockLocationProvider, (_, _) {});
    await tester.pump(const Duration(milliseconds: 1));
    expect(platform.tunnel, isNull);

    container.read(_started.notifier).set(true);
    await tester.pumpAndSettle();
    expect(platform.tunnel, const MockPoint(48.8, 2.3));

    final lookup = container.read(ipDetailsProvider.notifier) as _FakeLookup;
    lookup.look();
    await tester.pump(const Duration(milliseconds: 1));
    expect(platform.tunnel, const MockPoint(48.8, 2.3));
    lookup.moveTo(35.6, 139.7);
    await tester.pump(const Duration(milliseconds: 1));
    expect(platform.tunnel, const MockPoint(35.6, 139.7));

    container.read(_started.notifier).set(false);
    await tester.pump(const Duration(milliseconds: 1));
    expect(platform.tunnel, isNull);
  });

  testWidgets('the location looked up before connecting is never used', (
    tester,
  ) async {
    final platform = _FakePlatform(mode: MockMode.tunnel);
    final container = _container(platform);
    container.listen(ipDetailsProvider, (_, _) {});
    container.listen(mockLocationProvider, (_, _) {});
    await tester.pump(const Duration(milliseconds: 1));

    container.read(_started.notifier).set(true);
    await tester.pumpAndSettle();
    expect(platform.tunnel, isNull);

    final lookup = container.read(ipDetailsProvider.notifier) as _FakeLookup;
    lookup.moveTo(35.6, 139.7);
    await tester.pump(const Duration(milliseconds: 1));
    expect(platform.tunnel, const MockPoint(35.6, 139.7));
  });

  testWidgets('a custom location ignores the VPN', (tester) async {
    final platform = _FakePlatform(mode: MockMode.custom)..custom = paris;
    final container = _container(platform);
    container.listen(mockLocationProvider, (_, _) {});
    await tester.pump(const Duration(milliseconds: 1));
    for (final started in [true, false]) {
      container.read(_started.notifier).set(started);
      await tester.pumpAndSettle();
      expect(platform.mode, MockMode.custom);
      expect(platform.custom, paris);
      expect(platform.tunnel, isNull);
    }
  });

  testWidgets('turning custom on without a place picks one first', (
    tester,
  ) async {
    final platform = _FakePlatform();
    await _pump(tester, _container(platform));
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(platform.mode, MockMode.off);

    platform.picked = paris;
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(platform.mode, MockMode.custom);
    expect(find.text('48.85840, 2.29450'), findsOneWidget);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(platform.mode, MockMode.tunnel);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(platform.mode, MockMode.off);
  });

  testWidgets('says how to set it up until Android allows it', (tester) async {
    final platform = _FakePlatform(allowed: false);
    await _pump(tester, _container(platform));
    expect(find.text('Choose Quartz in Developer options'), findsOneWidget);

    platform.allowed = true;
    final before = platform.resumed;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(platform.resumed, greaterThan(before));
    expect(find.text('Choose Quartz in Developer options'), findsNothing);
  });
}
