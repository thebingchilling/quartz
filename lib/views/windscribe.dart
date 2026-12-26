import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/windscribe/windscribe.dart';
import 'package:fl_clash/features/windscribe/windscribe_store.dart';
import 'package:fl_clash/icons/icons.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/proxies/top_bar.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Adds Windscribe's servers as a Clash profile of OpenVPN proxies and keeps
/// the list current. Asks for the OpenVPN credentials once.
class WindscribeView extends ConsumerStatefulWidget {
  const WindscribeView({super.key});

  @override
  ConsumerState<WindscribeView> createState() => _WindscribeViewState();
}

class _WindscribeViewState extends ConsumerState<WindscribeView> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _editing = false;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  WindscribeNotifier get _store => ref.read(windscribeProvider.notifier);

  Future<void> _refresh() async {
    await globalState.loadingRun(
      _store.refresh,
      title: context.appLocalizations.windscribeUpdate,
      tag: LoadingTag.profiles,
    );
  }

  Future<void> _saveCredentials() async {
    final username = _username.text.trim();
    final password = _password.text.trim();
    if (username.isEmpty || password.isEmpty) return;
    await _store.update(
      (state) => state.copyWith(username: username, password: password),
    );
    setState(() => _editing = false);
    await _refresh();
  }

  Widget _credentialsForm(AppLocalizations l) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _username,
            autocorrect: false,
            decoration: InputDecoration(labelText: l.windscribeUsername),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            autocorrect: false,
            decoration: InputDecoration(labelText: l.windscribePassword),
            onSubmitted: (_) => _saveCredentials(),
          ),
          const SizedBox(height: 8),
          Text(
            l.windscribeCredentialsDesc,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          PageAction(
            child: FilledButton(
              onPressed: _saveCredentials,
              child: Text(l.windscribeSave),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final settings = ref.watch(windscribeProvider);
    final isLoading = ref.watch(loadingProvider(LoadingTag.profiles));
    final updatedAt = settings.updatedAt;
    final askCredentials = !settings.hasCredentials || _editing;
    return CommonScaffold(
      title: l.windscribe,
      isLoading: isLoading,
      body: WindscribePinger(
        child: ListView(
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
          ).copyWith(top: context.contentTopPadding, bottom: 32),
          children: [
            if (askCredentials)
              _credentialsForm(l)
            else ...[
              generateSectionV3(
                items: [
                  ListItem(
                    leading: const GlyphIcon(AppGlyphs.sync),
                    title: Text(l.windscribeUpdate),
                    subtitle: Text(
                      updatedAt == null
                          ? l.windscribeNotAdded
                          : l.windscribeStatus(
                              settings.count,
                              updatedAt.getLastUpdateTimeDesc(context),
                            ),
                    ),
                    onTap: isLoading ? null : _refresh,
                  ),
                  ..._optionItems(l, settings),
                ],
                footer: l.windscribeListDesc,
              ),
              generateSectionV3(
                title: l.windscribeLocations,
                items: _locationItems(l, settings),
              ),
              generateSectionV3(
                spaced: true,
                items: [
                  ListItem(
                    leading: const GlyphIcon(AppGlyphs.key),
                    title: Text(l.windscribeCredentials),
                    subtitle: Text(settings.username),
                    trailing: TextButton(
                      onPressed: () => setState(() {
                        _username.text = settings.username;
                        _password.clear();
                        _editing = true;
                      }),
                      child: Text(l.windscribeChange),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _locationItems(AppLocalizations l, WindscribeSettings settings) {
    if (settings.servers.isEmpty || settings.profileId == null) {
      return [ListItem(title: Text(l.windscribeLocationsEmpty))];
    }
    return [
      for (final country in ref.watch(windscribeCountriesProvider))
        WindscribeCountryItem(country: country),
    ];
  }

  List<Widget> _optionItems(AppLocalizations l, WindscribeSettings settings) {
    return [
      ListItem<WindscribeProto>.options(
        leading: const GlyphIcon(AppGlyphs.vpn),
        title: Text(l.windscribeProtocol),
        subtitle: Text(settings.proto.name.toUpperCase()),
        dialogTitle: l.windscribeProtocol,
        options: WindscribeProto.values,
        value: settings.proto,
        textBuilder: (proto) => proto.name.toUpperCase(),
        onChanged: (proto) {
          if (proto == null || proto == settings.proto) return;
          unawaited(_store.applyOptions(proto: proto, port: 443));
        },
      ),
      ListItem<int>.options(
        leading: const GlyphIcon(AppGlyphs.link),
        title: Text(l.windscribePort),
        subtitle: Text('${settings.port}'),
        dialogTitle: l.windscribePort,
        options: settings.proto.ports,
        value: settings.port,
        textBuilder: (port) => '$port',
        onChanged: (port) {
          if (port == null || port == settings.port) return;
          unawaited(_store.applyOptions(port: port));
        },
      ),
    ];
  }
}

class _Flag extends StatelessWidget {
  const _Flag(this.countryCode);

  final String countryCode;

  @override
  Widget build(BuildContext context) {
    return Text(
      countryCode.countryFlagEmoji,
      style: context.textTheme.titleLarge?.copyWith(
        fontFamily: FontFamily.twEmoji.value,
      ),
    );
  }
}

/// A location: a tap writes the profile with its servers, which the proxies
/// page then offers.
class WindscribeCountryItem extends ConsumerWidget {
  const WindscribeCountryItem({
    super.key,
    required this.country,
    this.onSelected,
  });

  final WindscribeCountry country;
  final VoidCallback? onSelected;

  Future<void> _select(WidgetRef ref) async {
    await globalState.loadingRun(
      () => ref.read(windscribeProvider.notifier).selectCountry(country.name),
      title: country.name,
      tag: LoadingTag.profiles,
    );
    onSelected?.call();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final (:chosen, :pinned) = ref.watch(
      windscribeProvider.select(
        (s) => (
          chosen: windscribeCountryOf(s.servers, s.country) == country.name,
          pinned: s.pinned.contains(country.name),
        ),
      ),
    );
    final isLoading = ref.watch(loadingProvider(LoadingTag.profiles));
    final colorScheme = context.colorScheme;
    return ListItem(
      leading: _Flag(country.code),
      title: Text(country.name),
      subtitle: Text(
        [
          l.windscribeServerCount(country.count),
          if (country.ping case final ping?) '$ping ms',
          if (country.distance case final distance?) distanceText(distance),
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (chosen) const GlyphIcon(AppGlyphs.checkCircle),
          IconButton(
            tooltip: pinned ? l.unpin : l.pin,
            onPressed: () =>
                ref.read(windscribeProvider.notifier).togglePin(country.name),
            icon: GlyphIcon(
              AppGlyphs.pin,
              size: 20,
              fill: pinned ? 1 : 0,
              color: pinned
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant.opacity60,
            ),
          ),
        ],
      ),
      onTap: chosen || isLoading ? null : () => _select(ref),
    );
  }
}

/// Pings the servers of [country], or of every one, while its page shows: when
/// it opens, when the network or the list changes, and on a return to it once
/// the figures are [_staleAfter] old.
class WindscribePinger extends ConsumerStatefulWidget {
  const WindscribePinger({super.key, this.country, required this.child});

  final String? country;
  final Widget child;

  @override
  ConsumerState<WindscribePinger> createState() => _WindscribePingerState();
}

class _WindscribePingerState extends ConsumerState<WindscribePinger> {
  static const _staleAfter = Duration(minutes: 1);

  Object? _pinged;
  DateTime? _pingedAt;

  void _pingIfDue(Object subject) {
    final at = _pingedAt;
    if (_pinged == subject &&
        at != null &&
        DateTime.now().difference(at) < _staleAfter) {
      return;
    }
    _pinged = subject;
    _pingedAt = DateTime.now();
    final country = widget.country;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref
            .read(proxiesActionProvider.notifier)
            .pingWindscribe(country: country),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final connected = ref.watch(
      coreStatusProvider.select((status) => status == CoreStatus.connected),
    );
    final network = ref.watch(
      routeTrackerProvider.select((state) => state.hostEpoch),
    );
    final count = ref.watch(windscribeProvider.select((s) => s.servers.length));
    if (connected && count > 0 && PageActivityScope.isActiveOf(context)) {
      _pingIfDue((widget.country, network, count));
    }
    return widget.child;
  }
}

/// The locations alone, opened from the proxies page; picking one goes back.
class WindscribeLocationsView extends ConsumerWidget {
  const WindscribeLocationsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final countries = ref.watch(windscribeCountriesProvider);
    final fastestFirst = ref.watch(
      windscribeProvider.select((s) => s.fastestFirst),
    );
    final isLoading = ref.watch(loadingProvider(LoadingTag.profiles));
    return CommonScaffold(
      title: l.windscribeLocations,
      isLoading: isLoading,
      iconActions: [
        IconButtonData(
          glyph: AppGlyphs.speed,
          tooltip: l.windscribeFastestFirst,
          isSelected: fastestFirst,
          onPressed: () => ref
              .read(windscribeProvider.notifier)
              .update((s) => s.copyWith(fastestFirst: !s.fastestFirst)),
        ),
      ],
      body: WindscribePinger(
        child: ListView(
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
          ).copyWith(top: context.contentTopPadding, bottom: 32),
          children: [
            generateSectionV3(
              items: [
                for (final country in countries)
                  WindscribeCountryItem(
                    country: country,
                    onSelected: () {
                      if (context.mounted) Navigator.of(context).maybePop();
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One of two choices stacked in the bar, short enough that both fit a row.
class _BarOption extends StatelessWidget {
  const _BarOption({
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });

  final String label;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          minimumSize: const Size(72, 32),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: onPressed,
        iconAlignment: IconAlignment.end,
        icon: const GlyphIcon(AppGlyphs.chevronDown, size: 16),
        label: Text(label),
      ),
    );
  }
}

/// Puts the chosen location and a way to change it above the proxies.
class WindscribeProxiesHeader extends ConsumerWidget {
  const WindscribeProxiesHeader({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final (:country, :code) = ref.watch(
      windscribeProvider.select((s) {
        final country = windscribeCountryOf(s.servers, s.country);
        return (
          country: country,
          code:
              s.servers
                  .where((server) => server.country == country)
                  .firstOrNull
                  ?.countryCode ??
              '',
        );
      }),
    );
    final settings = ref.watch(
      windscribeProvider.select((s) => (proto: s.proto, port: s.port)),
    );
    final isLoading = ref.watch(loadingProvider(LoadingTag.profiles));
    final store = ref.read(windscribeProvider.notifier);
    Future<void> pick<T>(
      String title,
      List<T> options,
      T value,
      String Function(T) text,
      Future<void> Function(T) apply,
    ) async {
      final picked = await dialogs.showCommonDialog<T>(
        child: OptionsDialog<T>(
          title: title,
          options: options,
          value: value,
          textBuilder: text,
        ),
      );
      if (picked == null || picked == value) return;
      await globalState.loadingRun(
        () => apply(picked),
        title: title,
        tag: LoadingTag.profiles,
      );
    }

    return ProxiesTopBar(
      bar: CommonCard(
        radius: AppCorner.xl,
        child: Row(
          children: [
            Expanded(
              child: ListItem(
                padding: const EdgeInsets.only(left: 16, right: 8),
                minTileHeight: 72,
                leading: _Flag(code),
                title: Text(country ?? l.windscribe),
                subtitle: Text(l.windscribeChangeCountry),
                onTap: () => BaseNavigator.push<void>(
                  context,
                  const WindscribeLocationsView(),
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _BarOption(
                  label: settings.proto.name.toUpperCase(),
                  tooltip: l.windscribeProtocol,
                  onPressed: isLoading
                      ? null
                      : () => pick<WindscribeProto>(
                          l.windscribeProtocol,
                          WindscribeProto.values,
                          settings.proto,
                          (proto) => proto.name.toUpperCase(),
                          (proto) =>
                              store.applyOptions(proto: proto, port: 443),
                        ),
                ),
                _BarOption(
                  label: '${settings.port}',
                  tooltip: l.windscribePort,
                  onPressed: isLoading
                      ? null
                      : () => pick<int>(
                          l.windscribePort,
                          settings.proto.ports,
                          settings.port,
                          (port) => '$port',
                          (port) => store.applyOptions(port: port),
                        ),
                ),
              ],
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: l.windscribeRefresh,
              onPressed: isLoading
                  ? null
                  : () => globalState.loadingRun(
                      store.refresh,
                      title: l.windscribeUpdate,
                      tag: LoadingTag.profiles,
                    ),
              icon: const GlyphIcon(AppGlyphs.refresh, fill: 1),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
      child: WindscribePinger(country: country, child: child),
    );
  }
}
