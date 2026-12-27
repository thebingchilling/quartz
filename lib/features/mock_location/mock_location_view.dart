import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mock_location/mock_location.dart';

import 'mock_location_provider.dart';
import 'mock_location_strings.dart';
import 'mock_place_field.dart';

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
  final _placeFocus = FocusNode();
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
    _placeFocus.dispose();
    super.dispose();
  }

  void _toggle(MockMode mode, bool on) {
    if (on && mode == MockMode.custom) {
      final custom = ref.read(mockLocationProvider).value?.custom;
      if (custom == null) {
        _placeFocus.requestFocus();
        return;
      }
    }
    unawaited(_notifier.setMode(on ? mode : MockMode.off));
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
                title: Text(strings.openMaps),
                subtitle: Text(strings.openMapsDesc),
                onTap: () => unawaited(
                  ref.read(mockLocationPlatformProvider).openMaps(),
                ),
              ),
              MockPlaceField(focusNode: _placeFocus),
            ],
            footer: strings.place(status.custom),
          ),
        ],
      ),
    );
  }
}
