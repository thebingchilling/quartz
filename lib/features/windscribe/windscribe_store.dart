import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/auto_tunnel/auto_tunnel.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/ip_details.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'windscribe.dart';

class WindscribeSettings {
  const WindscribeSettings({
    this.username = '',
    this.password = '',
    this.proto = WindscribeProto.udp,
    this.port = 443,
    this.profileId,
    this.updatedAt,
    this.count = 0,
    this.servers = const [],
    this.country,
    this.pinned = const [],
    this.fastestFirst = false,
  });

  /// The OpenVPN credentials from Windscribe's config generator, not the
  /// account login.
  final String username;
  final String password;
  final WindscribeProto proto;
  final int port;
  final int? profileId;
  final DateTime? updatedAt;
  final int count;

  /// The list the profile was last written from, for the location picker.
  final List<WindscribeServer> servers;

  /// The location the profile holds the servers of; null until one is picked.
  final String? country;

  final List<String> pinned;
  final bool fastestFirst;

  bool get hasCredentials => username.isNotEmpty && password.isNotEmpty;

  WindscribeSettings copyWith({
    String? username,
    String? password,
    WindscribeProto? proto,
    int? port,
    int? profileId,
    DateTime? updatedAt,
    int? count,
    List<WindscribeServer>? servers,
    String? country,
    List<String>? pinned,
    bool? fastestFirst,
  }) => WindscribeSettings(
    username: username ?? this.username,
    password: password ?? this.password,
    proto: proto ?? this.proto,
    port: port ?? this.port,
    profileId: profileId ?? this.profileId,
    updatedAt: updatedAt ?? this.updatedAt,
    count: count ?? this.count,
    servers: servers ?? this.servers,
    country: country ?? this.country,
    pinned: pinned ?? this.pinned,
    fastestFirst: fastestFirst ?? this.fastestFirst,
  );

  Map<String, dynamic> toJson() => {
    'username': username,
    'password': password,
    'proto': proto.name,
    'port': port,
    'profileId': profileId,
    'updatedAt': updatedAt?.toIso8601String(),
    'count': count,
    'servers': [for (final server in servers) server.toJson()],
    'country': country,
    'pinned': pinned,
    'fastestFirst': fastestFirst,
  };

  factory WindscribeSettings.fromJson(Map<String, dynamic> json) =>
      WindscribeSettings(
        username: json['username'] as String? ?? '',
        password: json['password'] as String? ?? '',
        proto:
            WindscribeProto.values.asNameMap()[json['proto']] ??
            WindscribeProto.udp,
        port: json['port'] as int? ?? 443,
        profileId: json['profileId'] as int?,
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
        count: json['count'] as int? ?? 0,
        servers: [
          for (final item in json['servers'] as List? ?? const [])
            ?WindscribeServer.fromJson(item),
        ],
        country: json['country'] as String?,
        pinned: [...(json['pinned'] as List? ?? const []).whereType<String>()],
        fastestFirst: json['fastestFirst'] == true,
      );
}

final windscribeProfileActiveProvider = Provider<bool>((ref) {
  final profileId = ref.watch(windscribeProvider.select((s) => s.profileId));
  return profileId != null && profileId == ref.watch(currentProfileIdProvider);
});

/// The running Windscribe profile's servers by proxy name; empty while another
/// profile runs.
final windscribeNodesProvider = Provider<Map<String, WindscribeServer>>((ref) {
  if (!ref.watch(windscribeProfileActiveProvider)) return const {};
  final servers = ref.watch(windscribeProvider.select((s) => s.servers));
  return {
    for (final (server, name) in windscribeProxyNames(servers)) name: server,
  };
});

/// How far each server is, by proxy name; empty until the connection has been
/// placed without a tunnel.
final windscribeDistancesProvider = Provider<Map<String, int>>((ref) {
  final from = ref.watch(directPositionProvider);
  if (from == null) return const {};
  final servers = ref.watch(windscribeProvider.select((s) => s.servers));
  return {
    for (final (server, name) in windscribeProxyNames(servers))
      if (server.position case final to?) name: windscribeDistanceKm(from, to),
  };
});

typedef WindscribeCountry = ({
  String name,
  String code,
  int count,
  int? ping,
  int? distance,
});

/// The locations as listed: pinned ones first, the rest by name or, when the
/// user asked for that, by their best ping with a busy server's counted last.
final windscribeCountriesProvider =
    Provider.autoDispose<List<WindscribeCountry>>((ref) {
      final (:servers, :pinned, :fastestFirst) = ref.watch(
        windscribeProvider.select(
          (s) => (
            servers: s.servers,
            pinned: s.pinned,
            fastestFirst: s.fastestFirst,
          ),
        ),
      );
      final distances = ref.watch(windscribeDistancesProvider);
      final testUrl = ref.watch(realTestUrlProvider());
      final pings = ref.watch(
        delayDataSourceProvider.select((delays) => {...?delays[testUrl]}),
      );
      final byCountry = <String, List<(WindscribeServer, String)>>{};
      for (final entry in windscribeProxyNames(servers)) {
        (byCountry[entry.$1.country] ??= []).add(entry);
      }
      int? ping(String name) => (pings[name] ?? 0) > 0 ? pings[name] : null;
      final ranks = {
        for (final MapEntry(key: country, value: entries) in byCountry.entries)
          country: [
            for (final (server, name) in entries)
              windscribeRank(server, ping(name) ?? 0),
          ].where((rank) => rank > 0).minOrNull,
      };
      final names = windscribeCountries(servers, pinned);
      if (fastestFirst) {
        final listed = pinned.where(byCountry.containsKey).length;
        names.setAll(
          listed,
          names.sublist(listed).sorted((a, b) {
            final order = (ranks[a] ?? _unranked).compareTo(
              ranks[b] ?? _unranked,
            );
            return order == 0 ? a.compareTo(b) : order;
          }),
        );
      }
      return [
        for (final country in names)
          (
            name: country,
            code: byCountry[country]!.first.$1.countryCode,
            count: byCountry[country]!.length,
            ping: byCountry[country]!.map((e) => ping(e.$2)).nonNulls.minOrNull,
            distance: byCountry[country]!
                .map((e) => distances[e.$2])
                .nonNulls
                .minOrNull,
          ),
      ];
    });

const _unranked = 1 << 30;

/// Windscribe cards say all they have to in the compact height, which stands
/// in for the default one.
final proxyCardTypeProvider = Provider<ProxyCardType>((ref) {
  final type = ref.watch(proxiesStyleSettingProvider.select((s) => s.cardType));
  return type == ProxyCardType.shrink &&
          ref.watch(windscribeProfileActiveProvider)
      ? ProxyCardType.min
      : type;
});

final windscribeProvider =
    NotifierProvider<WindscribeNotifier, WindscribeSettings>(
      WindscribeNotifier.new,
    );

class WindscribeNotifier extends Notifier<WindscribeSettings> {
  static const _key = 'quartz.windscribe';
  static const label = 'windscribe';

  /// The same as a subscription's default; the list can always be updated
  /// by hand.
  static const staleAfter = Duration(hours: 24);

  final Completer<void> _loaded = Completer();

  @override
  WindscribeSettings build() {
    _load();
    return const WindscribeSettings();
  }

  Future<void> _load() async {
    try {
      final text = (await SharedPreferences.getInstance()).getString(_key);
      if (text != null) {
        state = WindscribeSettings.fromJson(
          (jsonDecode(text) as Map).cast<String, dynamic>(),
        );
      }
    } on Object catch (error) {
      commonPrint.log('Windscribe settings unreadable: $error');
    } finally {
      _loaded.complete();
    }
  }

  Future<void> update(
    WindscribeSettings Function(WindscribeSettings state) change,
  ) async {
    await _loaded.future;
    state = change(state);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(state.toJson()));
  }

  /// Downloads the server list and writes it into the Windscribe profile,
  /// adding the profile the first time.
  Future<int> refresh() async {
    await _loaded.future;
    if (!state.hasCredentials) {
      throw const FormatException('Enter the OpenVPN credentials first');
    }
    final servers = await WindscribeApi(request.dio).servers();
    await _writeProfile(
      servers,
      state.country ?? await _startingCountry(servers),
    );
    return servers.length;
  }

  Future<String?> _startingCountry(List<WindscribeServer> servers) async {
    final pinned = state.pinned.firstOrNull;
    if (pinned != null) return pinned;
    final candidates = {
      for (final server in servers) server.country: server,
    }.values;
    final core = ref.read(coreHandlerProvider);
    final pings = await Future.wait([
      for (final server in candidates) _pingOrNull(core, server),
    ]);
    return pings.nonNulls
        .sortedBy<num>((entry) => entry.$2)
        .firstOrNull
        ?.$1
        .country;
  }

  Future<(WindscribeServer, int)?> _pingOrNull(
    CoreController core,
    WindscribeServer server,
  ) async {
    try {
      final ping = await core.ping(server.host, windscribePingPort);
      return ping == null || ping <= 0 ? null : (server, ping);
    } on Object {
      return null;
    }
  }

  Future<void>? _loads;

  /// Updates the figures of the servers it holds and nothing else: writing the
  /// profile would reconnect.
  Future<void> refreshLoads() =>
      _loads ??= _refreshLoads().whenComplete(() => _loads = null);

  Future<void> _refreshLoads() async {
    try {
      final latest = {
        for (final server in await WindscribeApi(request.dio).servers())
          (server.datacenterId, server.name): server,
      };
      if (!ref.mounted) return;
      await update(
        (state) => state.copyWith(
          servers: [
            for (final server in state.servers)
              latest[(server.datacenterId, server.name)] ?? server,
          ],
        ),
      );
    } on Object catch (error) {
      commonPrint.log('Windscribe load update failed: $error');
    }
  }

  Future<void> togglePin(String country) => update(
    (state) => state.copyWith(
      pinned: state.pinned.contains(country)
          ? [...state.pinned.where((name) => name != country)]
          : [...state.pinned, country],
    ),
  );

  /// Rewrites the profile with [country]'s servers and makes it the one that
  /// runs, so the proxies page lists just that location.
  Future<void> selectCountry(String country) async {
    await _loaded.future;
    if (state.servers.isEmpty || !state.hasCredentials) return;
    await _writeProfile(state.servers, country);
    final profileId = state.profileId;
    if (profileId != null && ref.read(currentProfileIdProvider) != profileId) {
      ref.read(currentProfileIdProvider.notifier).value = profileId;
    }
  }

  /// Rewrites the profile from the list it holds with another protocol or
  /// port; no download is needed for that.
  Future<void> applyOptions({WindscribeProto? proto, int? port}) async {
    await update((state) => state.copyWith(proto: proto, port: port));
    if (state.profileId == null || state.servers.isEmpty) return;
    await _writeProfile(state.servers, state.country);
  }

  Future<void> _writeProfile(
    List<WindscribeServer> servers,
    String? country,
  ) async {
    final settings = state;
    final selected = windscribeCountryOf(servers, country);
    final yaml = buildWindscribeProfile(
      servers: servers,
      country: selected,
      username: settings.username,
      password: settings.password,
      proto: settings.proto,
      port: settings.port,
    );
    final existing = settings.profileId == null
        ? null
        : ref.read(profilesProvider).getProfile(settings.profileId!);
    final renames = windscribeRenames(servers);
    // Every apply reconnects, which is a fresh login to Windscribe.
    final unchanged =
        existing != null &&
        existing.label == label &&
        await _holds(existing, yaml);
    final profile = unchanged
        ? existing
        : await (existing?.copyWith(
                    label: label,
                    selectedMap: _renamedPick(existing.selectedMap, renames),
                  ) ??
                  Profile.normal(label: label))
              .saveFile(
                Uint8List.fromList(utf8.encode(yaml)),
                validate: (path, key) =>
                    ref.read(coreHandlerProvider).validateProfile(path, key),
              );
    if (existing == null) {
      ref.read(profilesActionProvider.notifier).putProfile(profile);
    } else if (!unchanged) {
      ref.read(profilesActionProvider.notifier).setProfileAndAutoApply(profile);
    }
    await _renameAutoTunnelTargets(profile.id, renames);
    await update(
      (state) => state.copyWith(
        profileId: profile.id,
        updatedAt: DateTime.now(),
        count: servers.length,
        servers: servers,
        country: selected,
      ),
    );
  }

  Map<String, String> _renamedPick(
    Map<String, String> selectedMap,
    Map<String, String> renames,
  ) {
    final renamed = renames[selectedMap[windscribeGroupName]];
    return renamed == null
        ? selectedMap
        : {...selectedMap, windscribeGroupName: renamed};
  }

  Future<void> _renameAutoTunnelTargets(
    int profileId,
    Map<String, String> renames,
  ) async {
    final targets = ref.read(autoTunnelProvider).targets;
    if (!targets.any(
      (target) =>
          target.profileId == profileId && renames.containsKey(target.proxy),
    )) {
      return;
    }
    await ref
        .read(autoTunnelProvider.notifier)
        .update(
          (state) =>
              state.renameProxies(profileId, windscribeGroupName, renames),
        );
  }

  Future<bool> _holds(Profile profile, String yaml) async {
    try {
      final file = await profile.file;
      return await file.exists() && await file.readAsString() == yaml;
    } on FileSystemException {
      return false;
    }
  }

  /// Run at startup: keeps an existing Windscribe profile's list current.
  Future<void> refreshIfStale() async {
    await _loaded.future;
    final updated = state.updatedAt;
    final profileId = state.profileId;
    if (profileId == null || !state.hasCredentials) return;
    final profile = ref.read(profilesProvider).getProfile(profileId);
    final outdated = state.country == null || profile?.label != label;
    if (outdated && state.servers.isNotEmpty) {
      final picked = state.country ?? profile?.selectedMap['Windscribe'];
      try {
        await _writeProfile(state.servers, picked);
      } on Object catch (error) {
        commonPrint.log('Windscribe profile rewrite failed: $error');
      }
      return;
    }
    final lacksSpeeds = state.servers.any((s) => s.linkMbps == null);
    if (!lacksSpeeds &&
        updated != null &&
        DateTime.now().difference(updated) < staleAfter) {
      return;
    }
    try {
      await refresh();
    } on Object catch (error) {
      commonPrint.log('Windscribe list update failed: $error');
    }
  }
}
