import 'dart:async';
import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart' show compute, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:path/path.dart';

class CoreController {
  static CoreController? _instance;
  late CoreHandlerInterface _interface;

  CoreController._internal() {
    if (system.isAndroid) {
      _interface = coreLib!;
    } else {
      _interface = coreService!;
    }
  }

  @visibleForTesting
  CoreController.test(this._interface) {
    _instance = this;
  }

  @visibleForTesting
  CoreController.scoped(this._interface);

  @visibleForTesting
  static void resetInstance() {
    _instance = null;
  }

  factory CoreController() {
    _instance ??= CoreController._internal();
    return _instance!;
  }

  Future<CoreLifecycleResult> start() => _interface.start();

  Future<CoreLifecycleResult> restart() => _interface.restart();

  Future<CoreLifecycleResult> stop() => _interface.stop();

  Future<CoreLifecycleResult> close() => _interface.close();

  static Future<void> ensureHomeDir() async {
    final homePath = await appPath.homeDirPath;
    final homeDir = Directory(homePath);
    final isExists = await homeDir.exists();
    if (!isExists) {
      await homeDir.create(recursive: true);
    }
    await system.grantHomeDirAccess(homePath);
  }

  static Future<void> initGeo() async {
    final homePath = await appPath.homeDirPath;
    // GEOIP.dat (geodata mode) and ASN.mmdb (IP-ASN rules) are rare enough to
    // leave out of the app; mihomo downloads either when a profile needs it.
    const geoFileNameList = [MMDB, GEOSITE];
    try {
      for (final geoFileName in geoFileNameList) {
        final geoFile = File(join(homePath, geoFileName));
        final isExists = await geoFile.exists();
        if (isExists) {
          continue;
        }
        final data = await rootBundle.load('assets/data/$geoFileName');
        final List<int> bytes = data.buffer.asUint8List();
        await geoFile.writeAsBytes(bytes, flush: true);
      }
    } catch (e) {
      commonPrint.log(
        'Failed to initialize geo data: $e',
        logLevel: LogLevel.error,
      );
      rethrow;
    }
  }

  Future<bool> init(int version) async {
    await ensureHomeDir();
    await initGeo();
    final homeDirPath = await appPath.homeDirPath;
    return _interface.init(InitParams(homeDir: homeDirPath, version: version));
  }

  FutureOr<bool> get isInit => _interface.isInit;

  Future<String> validateConfig(String path) async {
    final res = await _interface.validateConfig(path);
    return res;
  }

  /// An age-encrypted config is rewritten in place into its plaintext, and a
  /// share-link list into a config of its proxies.
  Future<String> validateProfile(
    String path, [
    String ageSecretKey = '',
  ]) async {
    final file = File(path);
    if (await file.isAgeEncrypted) {
      if (ageSecretKey.isEmpty) {
        throw const AgeSecretKeyRequiredException();
      }
      await file.safeWriteAsString(
        await _interface.decryptConfig(path, ageSecretKey),
      );
    }
    final message = await validateConfig(path);
    if (message.isEmpty) {
      final checked = await compute(_checkedYaml, await file.readAsString());
      if (checked.error != null) return checked.error!;
      final grouped = checked.grouped;
      if (grouped == null) return message;
      await file.safeWriteAsString(grouped);
      return validateConfig(path);
    }
    var proxies = const <Map<String, dynamic>>[];
    try {
      proxies = await _interface.convertProxies(path);
    } on Exception {
      // Not share links; maybe a bare server list.
    }
    if (proxies.isEmpty) {
      proxies = parseBareSocksList(await file.readAsString()) ?? const [];
    }
    if (proxies.isEmpty) {
      return message;
    }
    final config = withProxyGroup({'proxies': proxies}) ?? {'proxies': proxies};
    await file.safeWriteAsString(await encodeYamlTask(config));
    return validateConfig(path);
  }

  /// A share-link list, plain or base64, as proxy mappings.
  Future<List<Map<String, dynamic>>> convertProxies(String path) =>
      _interface.convertProxies(path);

  Future<List<String>> validateProxies(List<Map<String, dynamic>> proxies) {
    if (proxies.isEmpty) {
      return Future.value(const []);
    }
    return _interface.validateProxies(proxies);
  }

  Future<List<String>> validateFilters(List<String> filters) {
    if (filters.isEmpty) {
      return Future.value(const []);
    }
    return _interface.validateFilters(filters);
  }

  Future<List<String>> encodeShareLinks(List<Map<String, dynamic>> proxies) {
    if (proxies.isEmpty) {
      return Future.value(const []);
    }
    return _interface.encodeShareLinks(proxies);
  }

  Future<List<List<Map<String, dynamic>>>> decodeShareLinks(
    List<String> lines,
  ) {
    if (lines.isEmpty) {
      return Future.value(const []);
    }
    return _interface.decodeShareLinks(lines);
  }

  Future<String> validateConfigWithData(String data) async {
    final path = await appPath.tempFilePath;
    final file = File(path);
    await file.safeWriteAsString(data);
    final res = await _interface.validateConfig(path);
    await File(path).safeDelete();
    return res;
  }

  Future<String> updateConfig(UpdateParams updateParams) async {
    return _interface.updateConfig(updateParams);
  }

  Future<String> setupConfig({
    required SetupParams params,
    Future<void> Function()? preloadInvoke,
  }) async {
    if (preloadInvoke == null) {
      return _interface.setupConfig(params);
    }
    final (result, _) = await (
      _interface.setupConfig(params),
      preloadInvoke(),
    ).wait;
    return result;
  }

  Future<List<Group>> getProxiesGroups({
    required ProxiesSortType sortType,
    required DelayMap delayMap,
    required Map<String, String> selectedMap,
    required String defaultTestUrl,
  }) async {
    final proxiesData = await _interface.getProxies();
    return toGroupsTask(
      ComputeGroupsState(
        proxiesData: proxiesData,
        sortType: sortType,
        delayMap: delayMap,
        selectedMap: selectedMap,
        defaultTestUrl: defaultTestUrl,
      ),
    );
  }

  Future<ChangeProxyResult> changeProxy(ChangeProxyParams changeProxyParams) {
    return _interface.changeProxy(changeProxyParams);
  }

  Future<RouteSnapshot?> watchRoute(bool watch) {
    return _interface.watchRoute(watch);
  }

  Future<List<TrackerInfo>> getConnections() async {
    return _interface.getConnections();
  }

  Future<int> getConnectionCount() async {
    return _interface.getConnectionCount();
  }

  Future<void> closeConnection(String id) async {
    await _interface.closeConnection(id);
  }

  Future<void> closeConnections() async {
    await _interface.closeConnections();
  }

  Future<void> resetConnections() async {
    await _interface.resetConnections();
  }

  Future<List<ExternalProvider>> getExternalProviders() async {
    return _interface.getExternalProviders();
  }

  Future<ExternalProvider?> getExternalProvider(
    String externalProviderName,
  ) async {
    return _interface.getExternalProvider(externalProviderName);
  }

  Future<String> updateGeoData(String type) {
    return _interface.updateGeoData(type);
  }

  Future<String> sideLoadExternalProvider({
    required String providerName,
    required String data,
  }) {
    return _interface.sideLoadExternalProvider(
      providerName: providerName,
      data: data,
    );
  }

  Future<String> dumpRuleSet(String path) {
    return _interface.dumpRuleSet(path);
  }

  Future<RuleSetInfo> compileRuleSet(String name, {String url = ''}) {
    return _interface.compileRuleSet(name, url: url);
  }

  Future<String> updateExternalProvider({required String providerName}) async {
    return _interface.updateExternalProvider(providerName);
  }

  Future<bool> startListener() async {
    return _interface.startListener();
  }

  Future<bool> stopListener() async {
    return _interface.stopListener();
  }

  Future<Delay?> getDelay(String url, String proxyName) async {
    return _interface.asyncTestDelay(url, proxyName);
  }

  /// A handshake with [host] outside the tunnel, in milliseconds; negative
  /// when it failed, null when the Core did not answer.
  Future<int?> ping(String host, int port) => _interface.ping(host, port);

  Future<ProbeResult?> probe(ProbeParams params) => _interface.probe(params);

  Future<OutboundIpResult?> outboundIp(OutboundIpParams params) =>
      _interface.outboundIp(params);

  Future<List<ServiceCheckItem>> serviceCheck(ServiceCheckParams params) =>
      _interface.serviceCheck(params);

  Future<Map<String, dynamic>> getConfig(int id) async {
    return _readConfig(await appPath.getProfilePath(id.toString()));
  }

  Future<Map<String, dynamic>> getAppliedConfig() async {
    return _readConfig(await appPath.configFilePath);
  }

  Future<Map<String, dynamic>> _readConfig(String path) async {
    final data = Map<String, dynamic>.from(await _interface.getConfig(path));
    data['rules'] = data['rule'];
    data.remove('rule');
    return data;
  }

  Future<Traffic> getTraffic(bool onlyStatisticsProxy) async {
    return _interface.getTraffic(onlyStatisticsProxy);
  }

  Future<Traffic> getTotalTraffic(bool onlyStatisticsProxy) async {
    return _interface.getTotalTraffic(onlyStatisticsProxy);
  }

  Future<CoreMemoryStats?> getMemoryStats() async {
    return _interface.getMemoryStats();
  }

  Future<String?> getVersion() => _interface.getVersion();

  void resetTraffic() {
    _interface.resetTraffic();
  }

  void startLog() {
    _interface.startLog();
  }

  void stopLog() {
    _interface.stopLog();
  }

  void setRequestsWanted(bool wanted) {
    _interface.setRequestsWanted(wanted);
  }

  Future<void> requestGc() async {
    await _interface.forceGc();
  }

  Future<void> crash() async {
    await _interface.crash();
  }

  Future<String> clearEffect(int profileId) async {
    return _interface.clearEffect(profileId);
  }
}

final coreController = CoreController();

/// A config whose dialer chain loops is refused; one with proxies in no
/// group comes back with [withProxyGroup] applied.
({String? error, String? grouped}) _checkedYaml(String text) {
  final needsLoopCheck = text.contains('dialer-proxy');
  final needsGroup = !text.contains('proxy-groups') && text.contains('proxies');
  if (!needsLoopCheck && !needsGroup) return (error: null, grouped: null);
  final Object? config;
  try {
    config = loadPlainYaml(text);
  } on Exception {
    return (error: null, grouped: null);
  }
  final looping = loopingDialers(config);
  if (looping.isNotEmpty) {
    return (
      error: 'The dialer-proxy of ${looping.join(', ')} leads back to it',
      grouped: null,
    );
  }
  final grouped = needsGroup ? withProxyGroup(config) : null;
  return (error: null, grouped: grouped == null ? null : yaml.encode(grouped));
}

/// Proxies in no group end up only in mihomo's built-in GLOBAL, which the
/// proxies page hides, so a list of them gets the config converter's PROXY
/// group with an Auto pick and everything routed through it.
@visibleForTesting
Map<String, dynamic>? withProxyGroup(Object? config) {
  if (config is! Map) return null;
  final groups = config['proxy-groups'];
  if (groups is List && groups.isNotEmpty) return null;
  final names = [
    for (final proxy in (config['proxies'] as List?) ?? const [])
      if (proxy is Map && proxy['name'] is String) proxy['name'] as String,
  ];
  if (names.isEmpty) return null;
  const group = 'PROXY';
  const auto = 'Auto';
  final rules = config['rules'];
  return {
    ...config.cast<String, dynamic>(),
    'proxy-groups': [
      {
        'name': group,
        'type': 'select',
        'proxies': [if (names.length > 1) auto, ...names],
      },
      if (names.length > 1)
        {
          'name': auto,
          'type': 'url-test',
          'url': 'https://cp.cloudflare.com/generate_204',
          'interval': 600,
          'lazy': true,
          'proxies': names,
        },
    ],
    'rules': rules is List && rules.isNotEmpty ? rules : ['MATCH,$group'],
  };
}
