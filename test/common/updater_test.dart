import 'dart:io';

import 'package:fl_clash/common/updater.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('reads the build number from a Quartz release tag', () {
    expect(releaseBuildNumber('quartz-flclash-0.9.0-12'), 12);
    expect(releaseBuildNumber('quartz-1.0.0-58'), 58);
    expect(releaseBuildNumber('v0.9.0'), isNull);
  });

  group('updateAssetName', () {
    test('picks the APK for the device ABI', () {
      expect(
        updateAssetName(
          os: 'android',
          dartPlatform: '3.13.2 on "android_arm64"',
        ),
        'quartz-android-arm64-v8a.apk',
      );
      expect(
        updateAssetName(os: 'android', dartPlatform: '3.13.2 on "android_arm"'),
        'quartz-android-armeabi-v7a.apk',
      );
    });

    test('picks the Windows installer, nothing elsewhere', () {
      expect(
        updateAssetName(os: 'windows', dartPlatform: ''),
        'quartz-windows-amd64-setup.exe',
      );
      expect(updateAssetName(os: 'linux', dartPlatform: ''), isNull);
    });

    test('the portable zip updates to the portable zip', () {
      expect(
        updateAssetName(os: 'windows', dartPlatform: '', portable: true),
        'quartz-windows-amd64.zip',
      );
    });
  });

  test('tells an installed copy from the portable zip', () {
    final dir = Directory.systemTemp.createTempSync('quartz-updater');
    addTearDown(() => dir.deleteSync(recursive: true));
    expect(hasWindowsUninstaller(dir.path), isFalse);
    File(p.join(dir.path, 'unins000.exe')).createSync();
    expect(hasWindowsUninstaller(dir.path), isTrue);
  });

  test('downloads from the release the tag names', () {
    expect(
      releaseFileUrl('quartz-1.0.0-70', 'SHA256SUMS'),
      'https://github.com/thebingchilling/quartz/releases/download/quartz-1.0.0-70/SHA256SUMS',
    );
  });

  test('reads sha256sum output, with or without the ./ prefix', () {
    final a = 'A' * 64;
    final b = 'b' * 64;
    expect(
      parseChecksums(
        '$a  ./quartz-android-arm64-v8a.apk\n'
        '$b *quartz-windows-amd64-setup.exe\n'
        'not a checksum line\n',
      ),
      {
        'quartz-android-arm64-v8a.apk': 'a' * 64,
        'quartz-windows-amd64-setup.exe': b,
      },
    );
  });
}
