part of '../action.dart';

@Riverpod(keepAlive: true)
class CommonAction extends _$CommonAction {
  CoreController get _core => ref.read(coreHandlerProvider);
  bool _isUpdatingTraffic = false;

  @override
  void build() {}

  void toggleRunning() {
    final running = !ref.read(isStartProvider);
    unawaited(
      globalState.safeRun(
        () => ref
            .read(setupActionProvider.notifier)
            .setRunning(
              running,
              initialize: running && !ref.read(initProvider),
            ),
      ),
    );
  }

  void updateSpeedStatistics() {
    ref
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(showTrayTitle: !state.showTrayTitle));
  }

  void updateMode() {
    ref.read(patchClashConfigProvider.notifier).update((state) {
      final index = Mode.values.indexWhere((item) => item == state.mode);
      if (index == -1) return state;
      final nextIndex = index + 1 > Mode.values.length - 1 ? 0 : index + 1;
      return state.copyWith(mode: Mode.values[nextIndex]);
    });
  }

  Future<void> updateTraffic() async {
    if (_isUpdatingTraffic) {
      return;
    }
    _isUpdatingTraffic = true;
    try {
      final onlyStatisticsProxy = ref.read(
        appSettingProvider.select((state) => state.onlyStatisticsProxy),
      );
      final [traffic, totalTraffic] = await Future.wait([
        _readTraffic(() => _core.getTraffic(onlyStatisticsProxy)),
        _readTraffic(() => _core.getTotalTraffic(onlyStatisticsProxy)),
      ]);
      if (traffic != null) {
        ref.read(trafficsProvider.notifier).addTraffic(traffic);
      }
      if (totalTraffic != null) {
        ref.read(totalTrafficProvider.notifier).value = totalTraffic;
      }
    } finally {
      _isUpdatingTraffic = false;
    }
  }

  Future<Traffic?> _readTraffic(Future<Traffic> Function() request) async {
    try {
      return await request();
    } catch (error) {
      commonPrint.log(
        'updateTraffic error: $error',
        logLevel: coreFailureLogLevel(error),
      );
      return null;
    }
  }

  Future<void> checkForUpdate({bool prompt = false}) async {
    final asset = _updateAssetName();
    final current = await ref.read(mihomoVersionProvider.future);
    if (asset == null || current == null) return;
    final QuartzUpdate? update;
    try {
      update = await request.availableUpdate(
        currentMihomo: current,
        build: int.tryParse(globalState.packageInfo.buildNumber) ?? 0,
      );
    } catch (error) {
      commonPrint.log(
        'update check failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return;
    }
    ref.read(availableUpdateProvider.notifier).value = update;
    if (!prompt || update == null) return;
    if (await preferences.getDeclinedUpdate() == update.tag) return;
    final res = await dialogs.showMessage(
      title: currentAppLocalizations.updateAvailable,
      message: TextSpan(
        text: currentAppLocalizations.updateAvailableDesc(
          update.mihomo,
          current,
        ),
      ),
      confirmText: currentAppLocalizations.update,
      cancelText: currentAppLocalizations.later,
    );
    if (res == true) {
      await installUpdate(update);
    } else {
      await preferences.setDeclinedUpdate(update.tag);
    }
  }

  String? _updateAssetName() => updateAssetName(
    os: Platform.operatingSystem,
    dartPlatform: Platform.version,
    portable: Platform.environment.containsKey(portableExeEnv),
  );

  Future<void> installUpdate(QuartzUpdate update) async {
    final asset = _updateAssetName();
    if (asset == null) return;
    final file = await globalState.loadingRun(
      () => downloadUpdate(request.updateDio, update.tag, asset),
      title: currentAppLocalizations.update,
      tag: LoadingTag.checkUpdate,
    );
    if (file == null) return;
    final portable = Platform.environment[portableExeEnv];
    if (system.isAndroid) {
      await app?.installApk(file.path);
    } else if (Platform.isWindows && portable != null) {
      // The launcher exited after unpacking, so its file is free to replace;
      // started with afterUpdateArgument, it waits for this instance to exit.
      await file.copy(portable);
      await Process.start(portable, const [
        afterUpdateArgument,
      ], mode: ProcessStartMode.detached);
      await ref.read(systemActionProvider.notifier).handleExit();
    } else if (Platform.isWindows) {
      // The installer replaces the running files and starts Quartz again.
      await Process.start(file.path, const [
        '/SILENT',
        '/SUPPRESSMSGBOXES',
        '/NORESTART',
      ], mode: ProcessStartMode.detached);
      await ref.read(systemActionProvider.notifier).handleExit();
    }
  }
}
