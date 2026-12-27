import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:root_options/root_options.dart';

import 'root_options_provider.dart';
import 'root_options_strings.dart';

/// The entry in Quartz's settings, there only while the module is active.
List<Widget> rootOptionsItems(BuildContext context, WidgetRef ref) {
  if (ref.watch(rootModuleProvider).value == null) return const [];
  return [
    ListItem.open(
      leading: const GlyphIcon(AppGlyphs.key),
      title: Text(RootOptionsStrings.of(context).title),
      widget: const RootOptionsView(),
    ),
  ];
}

class RootOptionsView extends ConsumerWidget {
  const RootOptionsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = RootOptionsStrings.of(context);
    final module = ref.watch(rootModuleProvider);
    final status = module.value;
    return CommonScaffold(
      title: strings.title,
      body: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
        ).copyWith(top: context.contentTopPadding, bottom: 32),
        children: [
          generateSectionV3(
            items: [
              ListItem(
                leading: GlyphIcon(
                  status == null ? AppGlyphs.error : AppGlyphs.checkCircle,
                ),
                title: Text(strings.module),
                subtitle: Text(
                  status == null
                      ? strings.inactive
                      : strings.active(status.version),
                ),
              ),
              ListItem(
                leading: const GlyphIcon(AppGlyphs.refresh),
                title: Text(strings.checkAgain),
                onTap: module.isLoading
                    ? null
                    : () => ref.invalidate(rootModuleProvider),
              ),
            ],
            footer: status == null ? strings.inactiveDesc : strings.checkOnly,
          ),
          if (status != null) ...[
            _feature(strings, strings.hotspot, AppGlyphs.wifi, status.hotspot),
            _feature(strings, strings.mock, AppGlyphs.pin, status.mock),
          ],
        ],
      ),
    );
  }

  Widget _feature(
    RootOptionsStrings strings,
    String title,
    Glyph glyph,
    RootChecks checks,
  ) {
    final summary = checks.supported
        ? strings.supported
        : checks.values.any((missing) => missing?.isNotEmpty ?? false)
        ? strings.unsupported
        : strings.unknown;
    return generateSectionV3(
      title: title,
      items: [
        ListItem(leading: GlyphIcon(glyph), title: Text(summary)),
        for (final MapEntry(:key, value: missing) in checks.entries)
          ListItem(
            title: Text(strings.check(key)),
            subtitle: Text(
              missing == null
                  ? strings.noAnswer
                  : missing.isEmpty
                  ? strings.found
                  : strings.missing(missing.join(', ')),
            ),
          ),
      ],
    );
  }
}
