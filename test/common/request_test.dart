import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/request.dart';
import 'package:flutter_test/flutter_test.dart';

class _StalledHttpClient extends Fake implements HttpClient {
  @override
  Duration? connectionTimeout;

  @override
  String Function(Uri url)? findProxy;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      Completer<HttpClientRequest>().future;
}

class _HostAdapter implements HttpClientAdapter {
  _HostAdapter(this.byHost);

  final Map<String, ResponseBody Function()> byHost;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return byHost[options.uri.host]!();
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('getTextResponseForUrl propagates the typed DioException', () async {
    // flutter_test's mocked HttpClient answers every request with HTTP 400,
    // which Dio surfaces as a badResponse DioException.
    await expectLater(
      request.getTextResponseForUrl('http://127.0.0.1/anything'),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.badResponse,
        ),
      ),
    );
  });

  test('getFileResponseForUrl propagates the typed DioException', () async {
    await expectLater(
      request.getFileResponseForUrl('http://127.0.0.1/anything'),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.badResponse,
        ),
      ),
    );
  });

  group('latestReleaseTag', () {
    Request requestAnswering(Map<String, ResponseBody Function()> byHost) {
      return Request()..dio.httpClientAdapter = _HostAdapter(byHost);
    }

    test('reads the release from the API', () async {
      final request = requestAnswering({
        'api.github.com': () => ResponseBody.fromString(
          '{"tag_name":"v1.2.3","body":"notes"}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      });

      expect(await request.latestReleaseTag(mihomoRepository), 'v1.2.3');
    });

    test(
      'falls back to the release page when the API is rate limited',
      () async {
        final request = requestAnswering({
          'api.github.com': () => ResponseBody.fromString('{}', 403),
          'github.com': () => ResponseBody.fromString(
            '',
            302,
            headers: {
              HttpHeaders.locationHeader: [
                'https://github.com/MetaCubeX/mihomo/releases/tag/v1.2.4',
              ],
            },
          ),
        });

        expect(await request.latestReleaseTag(mihomoRepository), 'v1.2.4');
      },
    );

    test('fails instead of answering when neither endpoint does', () async {
      final request = requestAnswering({
        'api.github.com': () => ResponseBody.fromString('{}', 403),
        'github.com': () => ResponseBody.fromString('', 503),
      });

      await expectLater(
        request.latestReleaseTag(mihomoRepository),
        throwsA(isA<DioException>()),
      );
    });
  });

  group('availableUpdate', () {
    Request requestAnswering({
      required String tag,
      required ResponseBody Function() releaseInfo,
    }) {
      final request = Request();
      request.dio.httpClientAdapter = _HostAdapter({
        'api.github.com': () => ResponseBody.fromString(
          jsonEncode({'tag_name': tag}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      });
      request.updateDio.httpClientAdapter = _HostAdapter({
        'github.com': releaseInfo,
      });
      return request;
    }

    ResponseBody info(String mihomo) => ResponseBody.fromString(
      jsonEncode({'build': 70, 'mihomo': mihomo}),
      200,
    );

    test('offers a newer build that ships a newer mihomo', () async {
      final request = requestAnswering(
        tag: 'quartz-1.0.0-70',
        releaseInfo: () => info('v1.19.33'),
      );

      final update = await request.availableUpdate(
        currentMihomo: 'v1.19.32',
        build: 66,
      );

      expect(update?.tag, 'quartz-1.0.0-70');
      expect(update?.mihomo, 'v1.19.33');
    });

    test('ignores a newer build on the same mihomo', () async {
      final request = requestAnswering(
        tag: 'quartz-1.0.0-70',
        releaseInfo: () => info('v1.19.32'),
      );

      expect(
        await request.availableUpdate(currentMihomo: 'v1.19.32', build: 66),
        isNull,
      );
    });

    test('ignores a build that is not newer', () async {
      final request = requestAnswering(
        tag: 'quartz-1.0.0-66',
        releaseInfo: () => throw StateError('release.json was fetched'),
      );

      expect(
        await request.availableUpdate(currentMihomo: 'v1.19.30', build: 66),
        isNull,
      );
    });

    test('ignores a release without release.json', () async {
      final request = requestAnswering(
        tag: 'quartz-1.0.0-70',
        releaseInfo: () => ResponseBody.fromString('Not Found', 404),
      );

      expect(
        await request.availableUpdate(currentMihomo: 'v1.19.30', build: 66),
        isNull,
      );
    });
  });

  group('downloadTarget', () {
    test('sends a URL without credentials unchanged', () {
      final target = downloadTarget('https://example.com/a.yaml?x=1');

      expect(target.uri.toString(), 'https://example.com/a.yaml?x=1');
      expect(target.headers, isEmpty);
    });

    test('moves decoded credentials into the Authorization header', () {
      for (final url in [
        'https://me@mail.com:p:w@dav.example.com/dav/a.yaml',
        'https://me%40mail.com:p%3Aw@dav.example.com/dav/a.yaml',
      ]) {
        final target = downloadTarget(url);

        expect(target.uri.toString(), 'https://dav.example.com/dav/a.yaml');
        expect(
          target.headers[HttpHeaders.authorizationHeader],
          'Basic ${base64.encode(utf8.encode('me@mail.com:p:w'))}',
        );
      }
    });
  });

  group('decompressUnlabeled', () {
    final yaml = utf8.encode('proxies: []\n');

    test('inflates a gzip or zlib body that arrived unlabeled', () {
      for (final codec in [gzip, zlib]) {
        final body = Uint8List.fromList(codec.encode(yaml));

        expect(decompressUnlabeled(body), yaml);
      }
    });

    test('leaves a plain body untouched', () {
      final body = Uint8List.fromList(yaml);

      expect(decompressUnlabeled(body), same(body));
    });

    test('keeps a body that only starts like gzip', () {
      final body = Uint8List.fromList([0x1f, 0x8b, 1, 2, 3]);

      expect(decompressUnlabeled(body), same(body));
    });
  });

  testWidgets('a stalled download fails at the shared download deadline', (
    tester,
  ) async {
    late final Future<Response<String>> pending;
    HttpOverrides.runZoned(() {
      pending = Request().getTextResponseForUrl('http://127.0.0.1/stalled');
    }, createHttpClient: (_) => _StalledHttpClient());
    var settled = false;
    final outcome = expectLater(
      pending.whenComplete(() => settled = true),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.receiveTimeout,
        ),
      ),
    );

    await tester.pump(downloadTimeoutDuration - const Duration(seconds: 1));
    expect(settled, isFalse);
    await tester.pump(const Duration(seconds: 1));
    await outcome;
  });
}
