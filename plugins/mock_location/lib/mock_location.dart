import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum MockMode { off, tunnel, custom }

/// What the service does right now: [waiting] has no location to report yet,
/// [call] gives the real one during a phone call.
enum MockState { idle, waiting, mocking, call, notAllowed }

@immutable
class MockPoint {
  const MockPoint(this.latitude, this.longitude);

  /// Null unless both are there and name a place on Earth.
  static MockPoint? of(Object? latitude, Object? longitude) {
    if (latitude is! num || longitude is! num) return null;
    if (!(latitude.abs() <= 90 && longitude.abs() <= 180)) return null;
    return MockPoint(latitude.toDouble(), longitude.toDouble());
  }

  /// The middle of the map counts only in a link to a map alone: a place's own
  /// can be far from it. A route names no single place, and an address such as
  /// "12, 5 Main Street" is no pair of coordinates.
  static MockPoint? parse(String text) {
    var decoded = text.trim();
    try {
      decoded = Uri.decodeFull(decoded);
    } on ArgumentError {
      decoded = text.trim();
    }
    if (decoded.contains('/maps/dir/') && !decoded.contains('destination=')) {
      return null;
    }
    const number = r'(-?\d{1,3}(?:\.\d+)?)';
    const pair = '$number,[\\s+]*$number';
    for (final pattern in [
      '!3d$number!4d$number',
      '/maps/(?:search|place)/$pair(?=[/?#]|\$)',
      '[?&](?:q|query|destination)=(?:loc:)?$pair(?=[&#(]|\\+\\(|\$)',
      '/maps/@$number,$number,',
      '[?&]ll=$pair(?=[&#]|\$)',
      '^$number\\s*[,\\s]\\s*$number\$',
    ]) {
      final match = RegExp(pattern).firstMatch(decoded);
      if (match == null) continue;
      return of(double.parse(match[1]!), double.parse(match[2]!));
    }
    return null;
  }

  final double latitude;
  final double longitude;

  Map<String, double> toMap() => {'latitude': latitude, 'longitude': longitude};

  @override
  bool operator ==(Object other) =>
      other is MockPoint &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';
}

@immutable
class MockStatus {
  const MockStatus({
    this.allowed = false,
    this.mode = MockMode.off,
    this.state = MockState.idle,
    this.custom,
  });

  factory MockStatus.fromMap(Map<Object?, Object?>? map) => MockStatus(
    allowed: map?['allowed'] == true,
    mode: MockMode.values.asNameMap()[map?['mode']] ?? MockMode.off,
    state: switch (map?['state']) {
      'WAITING' => MockState.waiting,
      'MOCKING' => MockState.mocking,
      'CALL' => MockState.call,
      'NOT_ALLOWED' => MockState.notAllowed,
      _ => MockState.idle,
    },
    custom: MockPoint.of(map?['latitude'], map?['longitude']),
  );

  final bool allowed;
  final MockMode mode;
  final MockState state;
  final MockPoint? custom;

  @override
  bool operator ==(Object other) =>
      other is MockStatus &&
      other.allowed == allowed &&
      other.mode == mode &&
      other.state == state &&
      other.custom == custom;

  @override
  int get hashCode => Object.hash(allowed, mode, state, custom);
}

class MockLocation {
  const MockLocation();

  static const _channel = MethodChannel('app.quartz/mock_location');

  Future<MockStatus> _call(String method, [Object? arguments]) async {
    if (!Platform.isAndroid) return const MockStatus();
    return MockStatus.fromMap(
      await _channel.invokeMapMethod<Object?, Object?>(method, arguments),
    );
  }

  Future<MockStatus> status() => _call('status');

  /// Goes on with the saved mode, or clears what an earlier run left behind.
  Future<MockStatus> resume() => _call('resume');

  Future<MockStatus> setMode(MockMode mode) => _call('setMode', mode.name);

  Future<MockStatus> setCustom(MockPoint? point) =>
      _call('setCustom', point?.toMap() ?? const <String, double>{});

  /// Null while there is no connected tunnel, which gives the real location.
  Future<MockStatus> setTunnel(MockPoint? point) =>
      _call('setTunnel', point?.toMap() ?? const <String, double>{});

  /// The app, or the browser without it.
  Future<void> openMaps() => _channel.invokeMethod<bool>('openMaps');

  Future<void> openDeveloperOptions() =>
      _channel.invokeMethod<bool>('openDeveloperOptions');
}
