import 'dart:async';

import 'package:fl_clash/common/ip_details.dart';
import 'package:fl_clash/features/mock_location/mock_location_link.dart';
import 'package:fl_clash/features/mock_location/mock_location_provider.dart';
import 'package:fl_clash/features/mock_location/mock_location_view.dart';
import 'package:fl_clash/providers/ip_details.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter/services.dart';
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
  int mapsOpened = 0;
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
  Future<MockStatus> setCustom(MockPoint? point) {
    custom = point;
    return status();
  }

  @override
  Future<MockStatus> setTunnel(MockPoint? point) {
    tunnel = point;
    return status();
  }

  @override
  Future<void> openMaps() async => mapsOpened++;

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

ProviderContainer _container(
  _FakePlatform platform, {
  MockPlaceReader? reader,
}) {
  final container = ProviderContainer(
    overrides: [
      mockLocationPlatformProvider.overrideWithValue(platform),
      if (reader != null) mockPlaceReaderProvider.overrideWithValue(reader),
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
      'https://www.google.com/maps/search/48.8584,+2.2945?entry=tts',
      'https://maps.google.com/?q=48.8584,2.2945&hl=en&entry=gps',
      'https://maps.google.com/maps?q=48.8584,2.2945+(Dropped+pin)',
      'https://maps.google.com/?ll=48.8584,2.2945&z=15',
      'https://www.google.com/maps/dir/?api=1&destination=48.8584,2.2945',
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
      'https://maps.google.com/?q=12,+5+Main+Street,+Paris&ftid=0x1:0x2',
      'https://maps.google.com/?q=12,+5th+Avenue&ftid=0x1:0x2',
      'https://www.google.com/maps/place/X/@48.8584,2.2945,11z?entry=tts',
      'https://www.google.com/maps/dir/A/B/data=!3d48.8584!4d2.2945',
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

  group('a pasted link', () {
    Future<MockPoint?> read(
      String text, [
      Map<String, String> hops = const {},
    ]) => readMockPlace(text, (link) async {
      final next = hops['$link'];
      return next == null ? null : Uri.parse(next);
    });

    test('is followed to its coordinates', () async {
      const hops = {
        'https://maps.app.goo.gl/abc': 'https://maps.google.com/?q=X&ftid=1',
        'https://maps.google.com/?q=X&ftid=1': '/maps?q=48.8584,2.2945',
      };
      expect(await read('https://maps.app.goo.gl/abc', hops), paris);
      expect(
        await read('Dropped pin\nhttp://maps.app.goo.gl/abc', hops),
        paris,
      );
      expect(await read('48.8584, 2.2945'), paris);
      expect(await read('https://maps.app.goo.gl/other', hops), isNull);
    });

    test('never leaves Google and never loops', () async {
      final asked = <String>[];
      Future<Uri?> redirect(Uri link) async {
        asked.add('$link');
        return Uri.parse('https://evil.example/maps/@1,2,3z');
      }

      for (final link in [
        'https://evil.example/@48.8,2.2,1z',
        'https://google.com.evil.example/x',
        'https://notgoogle.com/x',
        'https://google.com@evil.example/x',
      ]) {
        expect(await readMockPlace(link, redirect), isNull, reason: link);
      }
      expect(asked, isEmpty);
      expect(await readMockPlace('https://goo.gl/maps/a', redirect), isNull);
      expect(asked, hasLength(1));
      var hops = 0;
      expect(
        await readMockPlace('https://goo.gl/maps/a', (link) async {
          hops++;
          return link;
        }),
        isNull,
      );
      expect(hops, lessThan(10));
    });
  });

  group('the paste box', () {
    final box = find.byType(TextField);

    void clipboard(WidgetTester tester, String? text) {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method != 'Clipboard.getData') return null;
        return text == null ? null : {'text': text};
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
    }

    testWidgets('pastes, then clears', (tester) async {
      final platform = _FakePlatform();
      await _pump(tester, _container(platform));
      await tester.tap(find.text('Open Google Maps'));
      expect(platform.mapsOpened, 1);

      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      expect(platform.mode, MockMode.off);
      expect(tester.widget<TextField>(box).focusNode!.hasFocus, isTrue);
      expect(find.byTooltip('Clear'), findsNothing);

      clipboard(tester, ' 48.8584, 2.2945 ');
      await tester.tap(find.byTooltip('Paste'));
      await tester.pumpAndSettle();
      expect(platform.custom, paris);
      expect(find.text('Place set: 48.85840, 2.29450'), findsOneWidget);

      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      expect(platform.mode, MockMode.custom);

      await tester.tap(find.byTooltip('Clear'));
      await tester.pumpAndSettle();
      expect(platform.mode, MockMode.off);
      expect(platform.custom, isNull);
      expect(tester.widget<TextField>(box).controller!.text, isEmpty);
    });

    testWidgets('clearing leaves matching the VPN on', (tester) async {
      final platform = _FakePlatform(mode: MockMode.tunnel)..custom = paris;
      await _pump(tester, _container(platform));
      expect(
        tester.widget<TextField>(box).controller!.text,
        '48.85840, 2.29450',
      );
      await tester.tap(find.byTooltip('Clear'));
      await tester.pumpAndSettle();
      expect(platform.mode, MockMode.tunnel);
      expect(platform.custom, isNull);
    });

    testWidgets('says why a paste is no use and keeps the place', (
      tester,
    ) async {
      final platform = _FakePlatform()..custom = paris;
      await _pump(
        tester,
        _container(
          platform,
          reader: (text) async =>
              text == 'offline' ? throw TimeoutException(null) : null,
        ),
      );
      for (final (text, message) in [
        (null, 'There is no text to paste'),
        ('offline', "Couldn't read the link"),
        ('Eiffel Tower', 'No coordinates in this'),
      ]) {
        clipboard(tester, text);
        await tester.tap(find.byTooltip('Paste'));
        await tester.pumpAndSettle();
        expect(find.textContaining(message), findsOneWidget);
        expect(platform.custom, paris);
      }
    });

    testWidgets('reads a keyboard paste at once, typing only when done', (
      tester,
    ) async {
      final asked = <String>[];
      final platform = _FakePlatform();
      await _pump(
        tester,
        _container(
          platform,
          reader: (text) async {
            asked.add(text);
            return null;
          },
        ),
      );
      await tester.enterText(box, '48.8');
      await tester.enterText(box, '48.85');
      expect(asked, isEmpty);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      expect(asked, ['48.85']);
      const first = 'https://maps.app.goo.gl/aaaaaaaaaaaaaaaaa';
      const second = 'https://maps.app.goo.gl/bbbbbbbbbbbbbbbbb';
      await tester.enterText(box, first);
      await tester.enterText(box, second);
      expect(asked, ['48.85', first, second]);
      await tester.pumpAndSettle();
    });

    testWidgets('drops an answer that comes after clearing', (tester) async {
      final answer = Completer<MockPoint?>();
      final platform = _FakePlatform();
      await _pump(tester, _container(platform, reader: (_) => answer.future));
      await tester.enterText(box, 'https://maps.app.goo.gl/abc');
      await tester.pump();
      expect(find.text('Reading the link...'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear'));
      answer.complete(paris);
      await tester.pumpAndSettle();
      expect(platform.custom, isNull);
      expect(find.text('Reading the link...'), findsNothing);
    });
  });

  testWidgets('only one of the two is on at a time', (tester) async {
    final platform = _FakePlatform(mode: MockMode.custom)..custom = paris;
    await _pump(tester, _container(platform));
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(platform.mode, MockMode.tunnel);
    expect(tester.widget<Switch>(find.byType(Switch).last).value, isFalse);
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
