import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mock_location/mock_location.dart';

import 'mock_location_provider.dart';
import 'mock_location_strings.dart';

/// The entry in Quartz's settings.
class MockLocationItem extends StatelessWidget {
  const MockLocationItem({super.key});

  @override
  Widget build(BuildContext context) => ListItem.open(
    leading: const GlyphIcon(AppGlyphs.pin),
    title: Text(MockLocationStrings.of(context).title),
    widget: const MockLocationView(),
  );
}

class MockLocationView extends ConsumerStatefulWidget {
  const MockLocationView({super.key});

  @override
  ConsumerState<MockLocationView> createState() => _MockLocationViewState();
}

class _MockLocationViewState extends ConsumerState<MockLocationView> {
  late final Timer _refresh;

  MockLocationNotifier get _notifier => ref.read(mockLocationProvider.notifier);

  @override
  void initState() {
    super.initState();
    _refresh = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_notifier.refresh()),
    );
  }

  @override
  void dispose() {
    _refresh.cancel();
    super.dispose();
  }

  void _toggle(MockMode mode, bool on) {
    if (on && mode == MockMode.custom) {
      final custom = ref.read(mockLocationProvider).value?.custom;
      if (custom == null) {
        unawaited(_pick(turnOn: true));
        return;
      }
    }
    unawaited(_notifier.setMode(on ? mode : MockMode.off));
  }

  Future<void> _pick({bool turnOn = false}) async {
    final strings = MockLocationStrings.of(context);
    final point = await ref
        .read(mockLocationPlatformProvider)
        .pick(label: strings.useThis, notReady: strings.notReady);
    if (point == null || !mounted) return;
    await _notifier.setCustom(point);
    if (turnOn && mounted) await _notifier.setMode(MockMode.custom);
  }

  void _enter(String? text) {
    final point = MockPoint.parse(text ?? '');
    if (point != null) unawaited(_notifier.setCustom(point));
  }

  @override
  Widget build(BuildContext context) {
    final strings = MockLocationStrings.of(context);
    final status = ref.watch(mockLocationProvider).value ?? const MockStatus();
    return CommonScaffold(
      title: strings.title,
      body: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
        ).copyWith(top: context.contentTopPadding, bottom: 32),
        children: [
          if (!status.allowed)
            generateSectionV3(
              items: [
                ListItem(
                  leading: const GlyphIcon(AppGlyphs.error),
                  title: Text(strings.setup),
                  subtitle: Text(strings.setupDesc),
                  onTap: () => unawaited(
                    ref
                        .read(mockLocationPlatformProvider)
                        .openDeveloperOptions(),
                  ),
                ),
              ],
              footer: strings.setupFooter,
            ),
          generateSectionV3(
            items: [
              ListItem.toggle(
                leading: const GlyphIcon(AppGlyphs.vpn),
                title: Text(strings.matchVpn),
                subtitle: Text(strings.matchVpnDesc),
                value: status.mode == MockMode.tunnel,
                onChanged: (on) => _toggle(MockMode.tunnel, on),
              ),
              ListItem.toggle(
                leading: const GlyphIcon(AppGlyphs.pin),
                title: Text(strings.custom),
                subtitle: Text(strings.customDesc),
                value: status.mode == MockMode.custom,
                onChanged: (on) => _toggle(MockMode.custom, on),
              ),
            ],
            footer: '${strings.state(status.state)}. ${strings.footer}',
          ),
          generateSectionV3(
            title: strings.custom,
            items: [
              ListItem(
                leading: const GlyphIcon(AppGlyphs.openExternal),
                title: Text(strings.pick),
                subtitle: status.custom == null
                    ? null
                    : Text('${status.custom}'),
                onTap: () => unawaited(_pick()),
              ),
              ListItem.input(
                leading: const GlyphIcon(AppGlyphs.edit),
                title: Text(strings.enter),
                subtitle: Text(strings.enterHint),
                dialogTitle: strings.enter,
                value: status.custom == null ? '' : '${status.custom}',
                validator: (text) => MockPoint.parse(text ?? '') == null
                    ? strings.enterInvalid
                    : null,
                onChanged: _enter,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
