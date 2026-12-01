import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:fl_clash/common/exception.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'constant.dart';

/// The build in a `quartz-<version>-<build>` tag is the app's build number.
int? releaseBuildNumber(String tag) {
  final match = RegExp(r'-(\d+)$').firstMatch(tag);
  return match == null ? null : int.tryParse(match.group(1)!);
}

const portableExeEnv = 'QUARTZ_PORTABLE_EXE';

/// Kept in step with AFTER_UPDATE in services/launcher/src/main.rs.
const afterUpdateArgument = '--after-update';

/// What autostart and link handlers start: the standalone EXE outlives the
/// versioned folder it unpacks into, which a later version prunes.
String get appLaunchPath =>
    Platform.environment[portableExeEnv] ?? Platform.resolvedExecutable;

const releaseInfoAssetName = 'release.json';
const checksumsAssetName = 'SHA256SUMS';

@immutable
class QuartzUpdate {
  final String tag;
  final String mihomo;

  const QuartzUpdate({required this.tag, required this.mihomo});

  @override
  bool operator ==(Object other) =>
      other is QuartzUpdate && other.tag == tag && other.mihomo == mihomo;

  @override
  int get hashCode => Object.hash(tag, mihomo);
}

String releaseFileUrl(String tag, String name) =>
    'https://github.com/$repository/releases/download/$tag/$name';

String? updateAssetName({
  required String os,
  required String dartPlatform,
  bool portable = false,
}) => switch (os) {
  'android' =>
    dartPlatform.contains('arm64')
        ? 'quartz-android-arm64-v8a.apk'
        : 'quartz-android-armeabi-v7a.apk',
  'windows' when portable => 'quartz-windows-amd64-portable.exe',
  'windows' => 'quartz-windows-amd64-setup.exe',
  _ => null,
};

Map<String, String> parseChecksums(String text) {
  final checksums = <String, String>{};
  for (final line in text.split('\n')) {
    final match = RegExp(
      r'^([0-9a-fA-F]{64})\s+\*?(?:\./)?(.+?)\s*$',
    ).firstMatch(line);
    if (match != null) {
      checksums[match.group(2)!] = match.group(1)!.toLowerCase();
    }
  }
  return checksums;
}

Future<String> expectedChecksum(Dio dio, String tag, String fileName) async {
  final response = await dio.get<String>(
    releaseFileUrl(tag, checksumsAssetName),
    options: Options(responseType: ResponseType.plain),
  );
  final checksum = parseChecksums(response.data ?? '')[fileName];
  if (checksum == null) {
    throw MessageException('SHA256SUMS has no entry for $fileName');
  }
  return checksum;
}

Future<String> fileSha256(String path) => Isolate.run(
  () async => (await sha256.bind(File(path).openRead()).first).toString(),
);

/// A release without SHA256SUMS fails closed: an unverifiable file is never installed.
Future<File> downloadUpdate(
  Dio dio,
  String tag,
  String fileName, {
  ProgressCallback? onProgress,
}) async {
  final expected = await expectedChecksum(dio, tag, fileName);
  final dir = Directory(
    p.join((await getTemporaryDirectory()).path, 'updates'),
  );
  if (await dir.exists()) await dir.delete(recursive: true);
  await dir.create(recursive: true);
  final file = File(p.join(dir.path, fileName));
  await dio.download(
    releaseFileUrl(tag, fileName),
    file.path,
    onReceiveProgress: onProgress,
  );
  if (await fileSha256(file.path) != expected) {
    await file.delete();
    throw MessageException('$fileName does not match its SHA256SUMS entry');
  }
  return file;
}
