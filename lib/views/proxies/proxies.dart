import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/windscribe/windscribe_store.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/icons/icons.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/views/proxies/providers.dart';
import 'package:fl_clash/views/warp.dart';
import 'package:fl_clash/views/windscribe.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'setting.dart';
import 'tab.dart';

class ProxiesView extends ConsumerStatefulWidget {
  const ProxiesView({super.key});

  @override
  ConsumerState<ProxiesView> createState() => _ProxiesViewState();
}

class _ProxiesViewState extends ConsumerState<ProxiesView> {
  final GlobalKey<ProxiesTabViewState> _proxiesTabKey = GlobalKey();
  bool _hasProviders = false;
  bool _isTab = false;

  List<CommonPopupMenuItem> _buildMenuItems(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return [
      CommonPopupMenuItem(
        glyph: AppGlyphs.sliders,
        label: appLocalizations.settings,
        onPressed: () {
          showSheet(
            context: context,
            builder: (_) {
              return CommonScaffold(
                body: const ProxiesSetting(),
                title: appLocalizations.settings,
              );
            },
          );
        },
      ),
      if (_hasProviders)
        CommonPopupMenuItem(
          glyph: AppGlyphs.layers,
          label: appLocalizations.providers,
          onPressed: () {
            showExtend(
              context,
              builder: (_) {
                return const ProvidersView();
              },
            );
          },
        ),
      if (_isTab && DockedPageScope.of(context))
        CommonPopupMenuItem(
          glyph: AppGlyphs.bolt,
          label:
              '${appLocalizations.delayTest} · ${appLocalizations.delayTestAll}',
          onPressed: _testAll,
        ),
    ];
  }

  void _testSelected() {
    final group = _proxiesTabKey.currentState?.currentGroup;
    if (group == null) return;
    unawaited(
      ref.read(proxiesActionProvider.notifier).delayTestSelected(group.name),
    );
  }

  void _testAll() {
    unawaited(_proxiesTabKey.currentState?.delayTestCurrentGroup());
  }

  void _onSearch(String value) {
    ref.read(queryProvider(QueryTag.proxies).notifier).value = value;
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual(providersProvider.select((state) => state.isNotEmpty), (
      prev,
      next,
    ) {
      if (prev != next) {
        setState(() {
          _hasProviders = next;
        });
      }
    }, fireImmediately: true);
    ref.listenManual(
      proxiesStyleSettingProvider.select(
        (state) => state.type == ProxiesType.tab,
      ),
      (prev, next) {
        if (prev != next) {
          setState(() {
            _isTab = next;
          });
        }
      },
      fireImmediately: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final proxiesType = ref.watch(
      proxiesStyleSettingProvider.select((state) => state.type),
    );
    final isLoading = ref.watch(loadingProvider(LoadingTag.proxies));
    final windscribe = ref.watch(windscribeProfileActiveProvider);
    final body = switch (proxiesType) {
      ProxiesType.tab => ProxiesTabView(key: _proxiesTabKey),
      ProxiesType.list => const ProxiesListView(),
    };
    return CommonScaffold(
      isLoading: isLoading,
      resizeToAvoidBottomInset: false,
      primaryAction: _isTab
          ? IconButtonData(
              glyph: AppGlyphs.bolt,
              onPressed: _testSelected,
              tooltip: context.appLocalizations.delayTest,
            )
          : null,
      floatingActionButton: _isTab
          ? _DelayTestButtons(
              onTestSelected: _testSelected,
              onTestAll: _testAll,
            )
          : null,
      iconActions: [
        if (_isTab)
          IconButtonData(
            glyph: AppGlyphs.locate,
            onPressed: () {
              _proxiesTabKey.currentState?.scrollToGroupSelected();
            },
            tooltip: context.appLocalizations.scrollToSelected,
          ),
      ],
      menuItems: _buildMenuItems(context),
      title: context.appLocalizations.proxies,
      searchState: AppBarSearchState(onSearch: _onSearch),
      body: windscribe
          ? WindscribeProxiesHeader(child: body)
          : WarpProxiesHeader(child: body),
    );
  }
}

class _DelayTestButtons extends ConsumerWidget {
  const _DelayTestButtons({
    required this.onTestSelected,
    required this.onTestAll,
  });

  final VoidCallback onTestSelected;
  final VoidCallback onTestAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final groupName = ref.watch(
      proxiesTabControllerStateProvider.select(
        (state) => state.currentGroupName,
      ),
    );
    final testingAll = ref.watch(
      delayTestingGroupsProvider.select((state) => state.contains(groupName)),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 48,
          child: ElasticButton(
            enabled: !testingAll,
            child: FloatingActionButton(
              heroTag: null,
              backgroundColor: colorScheme.secondaryContainer,
              foregroundColor: colorScheme.onSecondaryContainer,
              onPressed: testingAll ? null : onTestAll,
              child: testingAll
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CommonCircleLoading(),
                    )
                  : Text(l.delayTestAll, style: context.textTheme.labelLarge),
            ),
          ),
        ),
        const SizedBox(width: 8),
        CommonFloatingActionButton(
          onPressed: onTestSelected,
          icon: const GlyphIcon(AppGlyphs.bolt, fill: 1),
          label: l.delayTestSelected,
        ),
      ],
    );
  }
}
