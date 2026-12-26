import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/windscribe/windscribe.dart';
import 'package:fl_clash/features/windscribe/windscribe_store.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/views.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _RecordingProxiesAction extends ProxiesAction {
  static final calls = <String>[];

  @override
  Future<void> pingWindscribe({String? country}) async {
    calls.add('ping ${country ?? 'every country'}');
  }

  @override
  Future<void> delayTestSelected(String groupName) async {
    calls.add('selected $groupName');
  }

  @override
  Future<void> delayTestPageGroup(
    String groupName, {
    bool matchSearch = true,
  }) async {
    calls.add('all $groupName');
  }
}

class _Windscribe extends WindscribeNotifier {
  @override
  WindscribeSettings build() => WindscribeSettings(
    servers: [
      for (final (index, country) in ['Albania', 'Japan', 'Peru'].indexed)
        WindscribeServer(
          country: country,
          countryCode: 'XX',
          name: '$country - One',
          datacenterId: index,
          iata: '',
          premium: true,
          usage: country == 'Japan' ? 90 : 5,
        ),
    ],
    country: 'Albania',
  );

  @override
  Future<void> update(
    WindscribeSettings Function(WindscribeSettings state) change,
  ) async => state = change(state);
}

void main() {
  late ProviderContainer container;

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    SharedPreferences.setMockInitialValues({});
    _RecordingProxiesAction.calls.clear();
    tester.view.physicalSize = const Size(412, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = Profile.normal().copyWith(currentGroupName: 'G');
    const group = Group(
      name: 'G',
      type: GroupType.Selector,
      all: [Proxy(name: 'A', type: 'Direct')],
    );
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        currentGroupsStateProvider.overrideWithValue(
          const GroupsState(value: [group]),
        ),
        groupsProvider.overrideWithValue([group]),
        proxiesActionProvider.overrideWith(_RecordingProxiesAction.new),
        windscribeProvider.overrideWith(_Windscribe.new),
        coreStatusProvider.overrideWithBuild((_, _) => CoreStatus.connected),
        delayDataSourceProvider.overrideWithBuild(
          (_, _) => {
            defaultTestUrl: {
              'Albania - One': 200,
              'Japan - One': 10,
              'Peru - One': 50,
            },
          },
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(412, 850);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(child: page),
      ),
    );
    await tester.pump();
  }

  List<String> countries(WidgetTester tester) => [
    for (final item in tester.widgetList<WindscribeCountryItem>(
      find.byType(WindscribeCountryItem),
    ))
      item.country.name,
  ];

  testWidgets('locations ping every server once as they open', (tester) async {
    await pumpPage(tester, const WindscribeLocationsView());
    await tester.pump();

    expect(_RecordingProxiesAction.calls, ['ping every country']);
    expect(find.text('1 servers · 200 ms'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('locations ping again after the network changes', (tester) async {
    await pumpPage(tester, const WindscribeLocationsView());
    container.read(routeTrackerProvider.notifier).bumpHostEpoch();
    await tester.pump();
    await tester.pump();

    expect(_RecordingProxiesAction.calls, hasLength(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a pin moves a country up and sorting leaves it there', (
    tester,
  ) async {
    await pumpPage(tester, const WindscribeLocationsView());
    expect(countries(tester), ['Albania', 'Japan', 'Peru']);

    await tester.tap(find.byTooltip('Fastest first'));
    await tester.pump();
    expect(countries(tester), ['Peru', 'Albania', 'Japan']);

    await tester.tap(find.byTooltip('Pin').last);
    await tester.pump();
    expect(countries(tester), ['Japan', 'Peru', 'Albania']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Test covers the selected node and All the group', (
    tester,
  ) async {
    await pumpPage(tester, const ProxiesView());

    Size buttonSize(String label) => tester.getSize(
      find.ancestor(
        of: find.text(label),
        matching: find.byType(FloatingActionButton),
      ),
    );
    expect(buttonSize('Test').height, 56);
    expect(buttonSize('All'), const Size.square(48));

    await tester.tap(find.text('Test'));
    await tester.tap(find.text('All'));
    await tester.pump();

    expect(_RecordingProxiesAction.calls, ['selected G', 'all G']);
    expect(
      tester.getCenter(find.text('Test')).dx,
      greaterThan(tester.getCenter(find.text('All')).dx),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the proxies bar is one row, protocol stacked over port', (
    tester,
  ) async {
    await pumpPage(
      tester,
      const WindscribeProxiesHeader(child: SizedBox.expand()),
    );

    final country = tester.getCenter(find.text('Albania'));
    final proto = tester.getRect(find.widgetWithText(TextButton, 'UDP'));
    final port = tester.getRect(find.widgetWithText(TextButton, '443'));
    final refresh = tester.getRect(
      find.ancestor(
        of: find.byTooltip('Refresh'),
        matching: find.byType(IconButton),
      ),
    );
    final bar = tester.getRect(find.byType(CommonCard));
    expect(proto.bottom, lessThanOrEqualTo(port.top));
    expect(proto.top, greaterThanOrEqualTo(bar.top));
    expect(port.bottom, lessThanOrEqualTo(bar.bottom));
    expect(refresh.left, greaterThan(port.right));
    expect(country.dx, lessThan(proto.left));
    expect(refresh.center.dy, moreOrLessEquals(bar.center.dy, epsilon: 1));
    expect(bar.height, lessThan(100));

    await tester.tap(find.text('UDP'));
    await tester.pumpAndSettle();
    expect(find.text('TCP'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
