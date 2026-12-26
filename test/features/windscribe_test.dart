import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/node_summary.dart';
import 'package:fl_clash/common/yaml.dart';
import 'package:fl_clash/features/auto_tunnel/auto_tunnel.dart';
import 'package:fl_clash/features/windscribe/windscribe.dart';
import 'package:fl_clash/features/windscribe/windscribe_store.dart';
import 'package:flutter_test/flutter_test.dart';

final _status = {
  'data': {
    'locations': {
      '1': {
        'name': 'Australia',
        'country_code': 'AU',
        'pops': [
          {
            'status': 1,
            'datacenter_id': 354,
            'iata_code': 'ADL',
            'name': 'Adelaide - Lofty',
            'usage': 5.5,
            'link_speed': '10000',
            'is_premium': 0,
          },
          {
            'status': 0,
            'datacenter_id': 355,
            'iata_code': 'ADL',
            'name': 'Adelaide - Offline',
            'is_premium': 0,
          },
        ],
      },
      '2': {
        'name': 'Albania',
        'country_code': 'AL',
        'pops': [
          {
            'status': 1,
            'datacenter_id': 283,
            'iata_code': 'TIA',
            'name': 'Tirana - Besa',
            'is_premium': 1,
          },
        ],
      },
      '3': {
        'name': 'New Zealand',
        'country_code': 'NZ',
        'pops': [
          {
            'status': 1,
            'datacenter_id': 99,
            'iata_code': 'AKL',
            'name': 'Auckland - Hauraki',
            'is_premium': 1,
          },
        ],
      },
    },
  },
};

class _HtmlLabelledJson implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode(_status),
    200,
    headers: {
      Headers.contentTypeHeader: ['text/html; charset=UTF-8'],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  test('reads the list though the API labels its JSON as HTML', () async {
    final dio = Dio()..httpClientAdapter = _HtmlLabelledJson();
    final servers = await WindscribeApi(dio).servers();
    expect(servers, hasLength(3));
  });

  test('reads the online servers and their hostnames', () {
    final servers = WindscribeApi.parseServers(_status);
    expect(servers.map((s) => s.host), [
      'tia-283.whiskergalaxy.com',
      'adl-354.whiskergalaxy.com',
      'akl-99.whiskergalaxy.com',
    ]);
    expect(servers.first.premium, isTrue);
  });

  test('builds OpenVPN proxies for the chosen country only', () {
    final yaml = buildWindscribeProfile(
      servers: WindscribeApi.parseServers(_status),
      country: 'Australia',
      username: 'u',
      password: 'p',
      proto: WindscribeProto.tcp,
      port: 8080,
    );
    expect(yaml, contains('type: openvpn'));
    expect(yaml, contains('proto: tcp'));
    expect(yaml, contains('port: 8080'));
    expect(yaml, contains('-----BEGIN CERTIFICATE-----'));
    expect(yaml, contains('-----BEGIN OpenVPN Static key V1-----'));
    expect(yaml, contains('proxies: ["Adelaide - Lofty"]'));
    expect(yaml, contains('server: adl-354.whiskergalaxy.com'));
    expect(yaml, isNot(contains('tia-283')));
    expect(yaml, isNot(contains('akl-99')));
    expect(yaml, contains('  - MATCH,windscribe'));
    expect(yaml, isNot(contains('url-test')));
    expect(yaml, isNot(contains('hidden: true')));
    expect(yaml, contains('dev: tun'));
    expect(yaml, contains('remote-dns-resolve: true'));
    expect(yaml, contains('dns: ["10.255.255.1"]'));
    expect(yaml, contains('  - DOMAIN-SUFFIX,whiskergalaxy.com,DIRECT'));
    expect(yaml, contains('  - GEOIP,LAN,DIRECT,no-resolve'));
    final proxy = ((loadPlainYaml(yaml) as Map)['proxies'] as List).single;
    expect(nodeSummary(proxy as Map), 'OpenVPN · TCP');
  });

  test('a country no longer listed falls back to the first one', () {
    final servers = WindscribeApi.parseServers(_status);
    expect(windscribeCountryOf(servers, 'Atlantis'), 'Albania');
    expect(windscribeCountryOf(servers, null), 'Albania');
    expect(windscribeCountryOf(servers, 'Australia'), 'Australia');
  });

  test('the server list survives a save, for the location picker', () {
    final servers = WindscribeApi.parseServers(_status);
    final restored = [
      for (final server in servers)
        WindscribeServer.fromJson(jsonDecode(jsonEncode(server.toJson())))!,
    ];
    expect(restored.map((s) => s.host), servers.map((s) => s.host));
    expect(restored.map((s) => s.isTenGigabit), [false, true, false]);
    expect(restored[1].usage, 5.5);
  });

  test('lists pinned countries first and none on its own', () {
    final servers = WindscribeApi.parseServers(_status);
    expect(windscribeCountries(servers), [
      'Albania',
      'Australia',
      'New Zealand',
    ]);
    expect(windscribeCountries(servers, ['New Zealand', 'Atlantis']), [
      'New Zealand',
      'Albania',
      'Australia',
    ]);
  });

  test('measures the distance to a server, but not to a virtual one', () {
    final [albania, australia, _] = WindscribeApi.parseServers(_status);
    const canberra = (-35.31, 149.19);
    expect(windscribeDistanceKm(canberra, australia.position!), 970);
    expect(windscribeDistanceKm(canberra, albania.position!), 15620);
    final virtual = WindscribeServer.fromJson({
      ...albania.toJson(),
      'physical': false,
    });
    expect(virtual!.position, isNull);
  });

  test('a busy server ranks after every quiet one', () {
    final quiet = WindscribeApi.parseServers(_status).first;
    final busy = WindscribeServer.fromJson({...quiet.toJson(), 'usage': 95})!;
    expect(windscribeRank(quiet, 300), lessThan(windscribeRank(busy, 10)));
    expect(windscribeRank(busy, -1), -1);
  });

  test('pins and the order survive a save', () {
    const settings = WindscribeSettings(pinned: ['Japan'], fastestFirst: true);
    final restored = WindscribeSettings.fromJson(
      (jsonDecode(jsonEncode(settings.toJson())) as Map).cast(),
    );
    expect(restored.pinned, ['Japan']);
    expect(restored.fastestFirst, isTrue);
  });

  test('picks saved with a country code follow the rename', () {
    final renames = windscribeRenames(WindscribeApi.parseServers(_status));
    expect(renames['NZ Auckland - Hauraki'], 'Auckland - Hauraki');
    const old = 'NZ Auckland - Hauraki';
    const settings = AutoTunnelSettings(
      rules: [
        AutoTunnelRule(
          id: 'a',
          target: TunnelTarget(profileId: 1, group: 'windscribe', proxy: old),
          endTarget: TunnelTarget(
            profileId: 2,
            group: 'windscribe',
            proxy: old,
          ),
        ),
        AutoTunnelRule(id: 'b', target: TunnelTarget(profileId: 1)),
      ],
    );
    final rules = settings.renameProxies(1, 'windscribe', renames).rules;
    expect(rules.first.target?.proxy, 'Auckland - Hauraki');
    expect(rules.first.endTarget?.proxy, old);
    expect(rules.last.target, const TunnelTarget(profileId: 1));
  });
}
