import 'package:material_ui/material_ui.dart';
import 'package:mock_location/mock_location.dart';

/// The add-on's own text, kept out of `arb/` so it stays self-contained.
class MockLocationStrings {
  const MockLocationStrings._(this._zh);

  factory MockLocationStrings.of(BuildContext context) => MockLocationStrings._(
    Localizations.localeOf(context).languageCode == 'zh',
  );

  final bool _zh;

  String get title => _zh ? '模拟位置' : 'Mock location';

  String get setup =>
      _zh ? '在开发者选项中选择 Quartz' : 'Choose Quartz in Developer options';
  String get setupDesc => _zh
      ? '点按打开，然后选择“选择模拟位置信息应用”，再选 Quartz。'
      : 'Tap to open, then "Select mock location app", then Quartz.';
  String get setupFooter => _zh
      ? '只需设置一次。如果没有开发者选项，请在“关于手机”中连续点按版本号七次。'
      : 'Needed once. If the phone has no Developer options, tap the build '
            'number in About phone seven times first.';

  String get matchVpn => _zh ? '匹配 VPN 位置' : 'Match the VPN';
  String get matchVpnDesc => _zh
      ? '使用已连接服务器的位置。未连接时使用真实位置。'
      : "Uses the connected server's location. Your real location when not "
            'connected.';
  String get custom => _zh ? '自定义位置' : 'Custom location';
  String get customDesc => _zh
      ? '使用您选择的位置，无论 VPN 是否连接。'
      : 'Uses the place you pick, with or without the VPN.';
  String get pick => _zh ? '在 Google 地图上选择' : 'Pick on Google Maps';
  String get enter => _zh ? '输入坐标或地图链接' : 'Enter coordinates or a Maps link';
  String get enterHint =>
      _zh ? '例如 48.8584, 2.2945' : 'For example 48.8584, 2.2945';
  String get enterInvalid => _zh
      ? '请输入坐标或完整的 Google 地图链接'
      : 'Enter coordinates or a full Google Maps link';
  String get useThis => _zh ? '使用十字标记处的位置' : 'Use the place under the cross';
  String get notReady => _zh ? '地图尚未加载完成' : "The map hasn't loaded yet";

  String get footer => _zh
      ? '应用可以看出位置是模拟的。通话期间会恢复真实位置。'
      : 'Apps can tell that the location is mocked. Phone calls get your real '
            'location.';

  String state(MockState state) => switch (state) {
    MockState.mocking => _zh ? '正在模拟位置' : 'Your location is mocked',
    MockState.waiting =>
      _zh ? '真实位置，等待 VPN 位置' : "Real location, waiting for the VPN's",
    MockState.call => _zh ? '通话期间使用真实位置' : 'Real location during the call',
    MockState.notAllowed =>
      _zh ? '真实位置，尚未选择 Quartz' : "Real location, Quartz isn't chosen yet",
    MockState.idle => _zh ? '真实位置' : 'Real location',
  };
}
