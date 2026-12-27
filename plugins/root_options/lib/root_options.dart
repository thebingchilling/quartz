import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The checks of one feature: what Android lacks for each, or null while the
/// process that would know hasn't answered.
typedef RootChecks = Map<String, List<String>?>;

@immutable
class RootModuleStatus {
  const RootModuleStatus({
    required this.version,
    required this.hotspot,
    required this.mock,
  });

  static RootModuleStatus? fromMap(Map<Object?, Object?>? map) {
    if (map == null || map['protocol'] != _protocol || map['active'] != true) {
      return null;
    }
    return RootModuleStatus(
      version: '${map['version'] ?? ''}',
      hotspot: _checks(map['hotspot']),
      mock: _checks(map['mock']),
    );
  }

  static const _protocol = 1;

  final String version;
  final RootChecks hotspot;
  final RootChecks mock;

  static RootChecks _checks(Object? value) => {
    if (value is Map)
      for (final MapEntry(:key, value: missing) in value.entries)
        '$key': missing is List ? [for (final name in missing) '$name'] : null,
  };
}

extension RootChecksExt on RootChecks {
  bool get supported =>
      isNotEmpty && values.every((missing) => missing?.isEmpty ?? false);
}

abstract final class RootOptions {
  static const _channel = MethodChannel('app.quartz/root_options');

  static Future<RootModuleStatus?> status() async {
    if (!Platform.isAndroid) return null;
    return RootModuleStatus.fromMap(
      await _channel
          .invokeMapMethod<Object?, Object?>('status')
          .timeout(const Duration(seconds: 10)),
    );
  }
}
