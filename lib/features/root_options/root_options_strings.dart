import 'package:material_ui/material_ui.dart';

/// The add-on's own text, kept out of `arb/` so it stays self-contained.
class RootOptionsStrings {
  const RootOptionsStrings._(this._zh);

  factory RootOptionsStrings.of(BuildContext context) => RootOptionsStrings._(
    Localizations.localeOf(context).languageCode == 'zh',
  );

  final bool _zh;

  String get title => _zh ? 'Root 选项' : 'Root options';
  String get module => _zh ? '模块' : 'Module';
  String active(String version) =>
      _zh ? '已激活 · 版本 $version' : 'Active · version $version';
  String get inactive => _zh ? '未激活' : 'Not active';
  String get inactiveDesc => _zh
      ? '模块已停止响应。请打开 Quartz Bridge 查看原因。'
      : 'The module stopped answering. Open Quartz Bridge to see why.';
  String get checkOnly => _zh
      ? '此版本的模块只检查手机支持哪些功能，不会更改任何内容。'
      : 'This version of the module only checks what the phone supports and '
            'changes nothing.';
  String get checkAgain => _zh ? '重新检查' : 'Check again';
  String get hotspot => _zh ? '热点共享 VPN' : 'VPN over hotspot';
  String get mock => _zh ? '模拟位置' : 'Mock location';
  String get supported =>
      _zh ? '手机支持，功能尚未推出' : 'Supported by this phone, not built yet';
  String get unsupported => _zh ? '手机不支持' : 'Not supported by this phone';
  String get unknown => _zh ? '尚未得到全部答复' : 'Not every part has answered yet';
  String get found => _zh ? '可用' : 'Found';
  String get noAnswer => _zh ? '无响应' : 'No answer';
  String missing(String names) => _zh ? '缺少 $names' : 'Missing $names';

  String check(String key) => switch (key) {
    'upstream' => _zh ? '通过 VPN 转发' : 'Routing through the VPN',
    'offload' => _zh ? '关闭网络加速' : 'Turning off acceleration',
    'location' => _zh ? '位置' : 'Location',
    'satellites' => _zh ? '卫星数据' : 'Satellite data',
    'wifi' => _zh ? 'Wi-Fi 扫描' : 'Wi-Fi scans',
    'cell' => _zh ? '基站数据' : 'Cell data',
    _ => key,
  };
}
