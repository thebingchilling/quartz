import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';

import 'windscribe_airports.dart';
import 'windscribe_keys.dart';

class WindscribeServer {
  const WindscribeServer({
    required this.country,
    required this.countryCode,
    required this.name,
    required this.datacenterId,
    required this.iata,
    required this.premium,
    required this.usage,
    this.linkMbps,
    this.physical = true,
  });

  final String country;
  final String countryCode;

  /// The city and node, e.g. "Adelaide - Lofty".
  final String name;
  final int datacenterId;
  final String iata;
  final bool premium;

  final double usage;

  final int? linkMbps;

  final bool physical;

  bool get isBusy => usage >= 80;

  (double, double)? get position => physical
      ? windscribeCities[name.split(' - ').first] ?? windscribeAirports[iata]
      : null;

  bool get isTenGigabit => linkMbps == 10000;

  String get host => '${iata.toLowerCase()}-$datacenterId.whiskergalaxy.com';

  Map<String, dynamic> toJson() => {
    'country': country,
    'countryCode': countryCode,
    'name': name,
    'datacenterId': datacenterId,
    'iata': iata,
    'premium': premium,
    'usage': usage,
    'linkMbps': linkMbps,
    'physical': physical,
  };

  static WindscribeServer? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['datacenterId'];
    final iata = json['iata'];
    if (id is! int || iata is! String) return null;
    return WindscribeServer(
      country: '${json['country'] ?? ''}',
      countryCode: '${json['countryCode'] ?? ''}',
      name: '${json['name'] ?? iata}',
      datacenterId: id,
      iata: iata,
      premium: json['premium'] == true,
      usage: (json['usage'] as num?)?.toDouble() ?? 0,
      linkMbps: json['linkMbps'] as int?,
      physical: json['physical'] != false,
    );
  }
}

/// Each server with the proxy name it has in the profile; a label two
/// servers share gets a number.
List<(WindscribeServer, String)> windscribeProxyNames(
  List<WindscribeServer> servers,
) {
  final seen = <String>{};
  String unique(String base) {
    var name = base;
    for (var n = 2; !seen.add(name); n++) {
      name = '$base $n';
    }
    return name;
  }

  return [for (final server in servers) (server, unique(server.name))];
}

/// By the country-prefixed names saved picks may still hold.
Map<String, String> windscribeRenames(List<WindscribeServer> servers) => {
  for (final (server, name) in windscribeProxyNames(servers))
    '${server.countryCode} $name': name,
};

List<String> windscribeCountries(
  List<WindscribeServer> servers, [
  List<String> pinned = const [],
]) {
  final countries = {for (final server in servers) server.country};
  return {...pinned.where(countries.contains), ...countries}.toList();
}

/// Rounded to 10 km: a server's position is only its city's airport.
int windscribeDistanceKm((double, double) from, (double, double) to) {
  const radians = pi / 180;
  final (fromLatitude, fromLongitude) = from;
  final (toLatitude, toLongitude) = to;
  final latitude = sin((toLatitude - fromLatitude) * radians / 2);
  final longitude = sin((toLongitude - fromLongitude) * radians / 2);
  final chord =
      latitude * latitude +
      cos(fromLatitude * radians) *
          cos(toLatitude * radians) *
          longitude *
          longitude;
  return (12742 * asin(sqrt(min(chord, 1))) / 10).round() * 10;
}

enum WindscribeProto {
  udp([443, 80, 53, 123, 1194, 54783]),
  tcp([443, 587, 21, 22, 80, 123, 143, 3306, 8080, 54783, 1194]);

  const WindscribeProto(this.ports);

  final List<int> ports;
}

/// Windscribe's public server list: the same request its website makes, with
/// the fixed token it uses for public data, so no account login is needed.
class WindscribeApi {
  WindscribeApi(this._dio);

  final Dio _dio;

  static const _url = 'https://api.windscribe.com/WebsiteStatus';

  /// The endpoint labels its JSON `text/html`, which Dio will not decode.
  Future<List<WindscribeServer>> servers() async {
    final response = await _dio.get<String>(
      _url,
      options: Options(
        headers: {'Authorization': 'Bearer 1234'},
        responseType: ResponseType.plain,
        receiveTimeout: const Duration(seconds: 20),
      ),
    );
    final json = jsonDecode(response.data ?? '');
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Unexpected server list response');
    }
    return parseServers(json);
  }

  static List<WindscribeServer> parseServers(Map<String, dynamic> json) {
    final data = json['data'];
    final locations = data is Map ? data['locations'] : null;
    if (locations is! Map) {
      throw const FormatException('No locations in the server list');
    }
    final servers = <WindscribeServer>[];
    for (final location in locations.values.whereType<Map>()) {
      final pops = location['pops'];
      if (pops is! List) continue;
      for (final pop in pops.whereType<Map>()) {
        final id = pop['datacenter_id'];
        final iata = pop['iata_code'];
        if (pop['status'] != 1 || id is! int || iata is! String) continue;
        servers.add(
          WindscribeServer(
            country: '${location['name'] ?? ''}',
            countryCode: '${location['country_code'] ?? ''}',
            name: '${pop['name'] ?? iata}',
            datacenterId: id,
            iata: iata,
            premium: pop['is_premium'] == 1,
            usage: (pop['usage'] as num?)?.toDouble() ?? 0,
            linkMbps: int.tryParse('${pop['link_speed']}') ?? 0,
            physical: pop['is_physical'] != 0,
          ),
        );
      }
    }
    servers.sort(
      (a, b) => a.country == b.country
          ? a.name.compareTo(b.name)
          : a.country.compareTo(b.country),
    );
    return servers;
  }
}

String _quote(String value) =>
    '"${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

String _block(String text, String indent) =>
    text.trim().split('\n').map((line) => '$indent${line.trim()}').join('\n');

const windscribeGroupName = 'windscribe';

int windscribeRank(WindscribeServer server, int ping) =>
    ping > 0 && server.isBusy ? ping + 100000 : ping;

/// Every server answers OpenVPN over TCP here whatever the profile uses.
const windscribePingPort = 443;

/// The resolver every Windscribe server offers inside its tunnel.
const windscribeDns = '10.255.255.1';

/// The country a profile is written for: [chosen] while the list still has
/// it, else the first one listed.
String? windscribeCountryOf(List<WindscribeServer> servers, String? chosen) {
  final countries = windscribeCountries(servers);
  return countries.contains(chosen) ? chosen : countries.firstOrNull;
}

/// The servers of [country] as mihomo `openvpn` proxies in the one Windscribe
/// group, so the proxies page offers only that country's nodes.
String buildWindscribeProfile({
  required List<WindscribeServer> servers,
  required String? country,
  required String username,
  required String password,
  required WindscribeProto proto,
  required int port,
}) {
  final selected = windscribeCountryOf(servers, country);
  final named = [
    for (final entry in windscribeProxyNames(servers))
      if (entry.$1.country == selected) entry,
  ];
  final lines = <String>['proxies:'];
  for (final (server, name) in named) {
    lines.addAll([
      '  - name: ${_quote(name)}',
      '    type: openvpn',
      '    server: ${server.host}',
      '    port: $port',
      '    proto: ${proto.name}',
      '    dev: tun',
      '    username: ${_quote(username)}',
      '    password: ${_quote(password)}',
      '    cipher: AES-256-GCM',
      '    data-ciphers: [AES-256-GCM, AES-256-CBC, AES-128-GCM]',
      '    auth: SHA512',
      '    key-direction: "1"',
      '    udp: true',
      '    remote-dns-resolve: true',
      '    dns: ["$windscribeDns"]',
      '    ca: |',
      _block(windscribeCa, '      '),
      '    tls-auth: |',
      _block(windscribeTlsAuth, '      '),
    ]);
  }
  lines.addAll([
    'proxy-groups:',
    '  - name: $windscribeGroupName',
    '    type: select',
    '    proxies: [${named.map((entry) => _quote(entry.$2)).join(', ')}]',
    'rules:',
    '  - DOMAIN-SUFFIX,whiskergalaxy.com,DIRECT',
    '  - GEOIP,LAN,DIRECT,no-resolve',
    '  - MATCH,$windscribeGroupName',
  ]);
  return '${lines.join('\n')}\n';
}
