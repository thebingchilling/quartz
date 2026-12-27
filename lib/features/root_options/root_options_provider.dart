import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:root_options/root_options.dart';

final rootModuleReaderProvider = Provider<Future<RootModuleStatus?> Function()>(
  (_) => RootOptions.status,
);

/// The module's report, null unless it is active; asked again on every resume.
final rootModuleProvider =
    AsyncNotifierProvider<RootModuleNotifier, RootModuleStatus?>(
      RootModuleNotifier.new,
    );

class RootModuleNotifier extends AsyncNotifier<RootModuleStatus?> {
  @override
  Future<RootModuleStatus?> build() {
    final listener = AppLifecycleListener(onResume: ref.invalidateSelf);
    ref.onDispose(listener.dispose);
    return _read();
  }

  Future<RootModuleStatus?> _read() async {
    try {
      return await ref.read(rootModuleReaderProvider)();
    } on Exception {
      return null;
    }
  }
}
