import 'dart:async';

import 'package:fl_clash/common/ip_details.dart';
import 'package:fl_clash/providers/ip_details.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mock_location/mock_location.dart';

final mockLocationPlatformProvider = Provider<MockLocation>(
  (_) => const MockLocation(),
);

final mockLocationProvider =
    AsyncNotifierProvider<MockLocationNotifier, MockStatus>(
      MockLocationNotifier.new,
    );

class MockLocationNotifier extends AsyncNotifier<MockStatus> {
  ProviderSubscription<AsyncValue<IpDetails>>? _lookup;

  /// Where the phone really was just before connecting.
  IpDetails? _beforeStart;

  MockLocation get _platform => ref.read(mockLocationPlatformProvider);

  @override
  Future<MockStatus> build() async {
    final lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_run(_platform.resume)),
    );
    ref.onDispose(lifecycle.dispose);
    ref.onDispose(() => _lookup?.close());
    ref.listen(isStartProvider, (_, started) {
      if (started) {
        _beforeStart = ref.exists(ipDetailsProvider)
            ? ref.read(ipDetailsProvider).value
            : null;
      } else {
        unawaited(_run(() => _platform.setTunnel(null)));
      }
      _followTunnel();
    });
    listenSelf((previous, next) {
      if (previous?.value?.mode != next.value?.mode) _followTunnel();
    });
    return _platform.resume();
  }

  Future<void> setMode(MockMode mode) => _run(() => _platform.setMode(mode));

  Future<void> setCustom(MockPoint point) =>
      _run(() => _platform.setCustom(point));

  /// Without a place there is nothing to mock, so the custom mode ends too.
  Future<void> clearCustom() async {
    if (state.value?.mode == MockMode.custom) await setMode(MockMode.off);
    await _run(() => _platform.setCustom(null));
  }

  Future<void> refresh() => _run(_platform.status);

  Future<void> _run(Future<MockStatus> Function() call) async {
    final next = await call();
    if (ref.mounted) state = AsyncData(next);
  }

  void _followTunnel() {
    if (ref.read(isStartProvider) && state.value?.mode == MockMode.tunnel) {
      _lookup ??= ref.listen(ipDetailsProvider, _onExit, fireImmediately: true);
      return;
    }
    _lookup?.close();
    _lookup = null;
  }

  /// A lookup under way or failed keeps the last exit, rather than giving the
  /// real location between two servers.
  void _onExit(AsyncValue<IpDetails>? _, AsyncValue<IpDetails> next) {
    if (next is! AsyncData<IpDetails> || next.isLoading) return;
    if (identical(next.value, _beforeStart)) return;
    final point = MockPoint.of(next.value.latitude, next.value.longitude);
    if (point == null) return;
    unawaited(_run(() => _platform.setTunnel(point)));
  }
}
