import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mock_location/mock_location.dart';

typedef MockPlaceReader = Future<MockPoint?> Function(String text);

final mockPlaceReaderProvider = Provider<MockPlaceReader>(
  (_) =>
      (text) => readMockPlace(text, _redirect),
);

const _maxHops = 6;
const _timeout = Duration(seconds: 10);

final _link = RegExp(r'https?://\S+', caseSensitive: false);
final _googleHost = RegExp(
  r'^(?:(?:maps\.app\.)?goo\.gl|(?:[a-z0-9-]+\.)*google\.(?:com|[a-z]{2}|com?\.[a-z]{2}))$',
);

/// Null without coordinates; throws when a short link can't be looked up. The
/// page itself is never read, since its coordinates can be a default map.
Future<MockPoint?> readMockPlace(
  String text,
  Future<Uri?> Function(Uri link) redirect,
) async {
  final found = _link.firstMatch(text)?[0];
  if (found == null) return MockPoint.parse(text);
  var link = Uri.tryParse(found);
  for (var hop = 0; link != null && hop <= _maxHops; hop++) {
    if (!_googleHost.hasMatch(link.host)) return null;
    final point = MockPoint.parse('$link');
    if (point != null || hop == _maxHops) return point;
    final next = await redirect(link.replace(scheme: 'https'));
    link = next == null ? null : link.resolveUri(next);
  }
  return null;
}

Future<Uri?> _redirect(Uri link) async {
  final client = HttpClient()..badCertificateCallback = (_, _, _) => false;
  try {
    return await Future(() async {
      final request = await client.getUrl(link);
      request.followRedirects = false;
      final response = await request.close();
      final location = response.headers.value(HttpHeaders.locationHeader);
      return location == null ? null : Uri.tryParse(location);
    }).timeout(_timeout);
  } finally {
    client.close(force: true);
  }
}
