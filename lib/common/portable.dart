import 'dart:io';

/// Set by the standalone EXE's launcher to its own path.
const _portableExeEnv = 'QUARTZ_PORTABLE_EXE';

/// What autostart and link handlers start: the standalone EXE outlives the
/// versioned folder it unpacks into, which a later version prunes.
String get appLaunchPath =>
    Platform.environment[_portableExeEnv] ?? Platform.resolvedExecutable;
