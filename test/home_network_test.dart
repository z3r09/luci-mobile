import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luci_mobile/screens/home_screen.dart';
import 'package:luci_mobile/services/mock_api_service.dart';
import 'package:luci_mobile/services/mock_auth_service.dart';
import 'package:luci_mobile/services/throughput_service.dart';
import 'package:luci_mobile/state/app_state.dart';
import 'package:luci_mobile/state/app_state_provider.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:luci_mobile/models/home_network.dart';

void main() {
  test('groups MX4300-style networks and uses the most specific subnet', () {
    final data = {
      'interfaceDump': {
        'interface': [
          {
            'interface': 'lan', 'up': true, 'proto': 'static',
            'ipv4-address': [{'address': '10.10.10.1', 'mask': 16}],
          },
          {
            'interface': 'iot', 'up': true, 'proto': 'static',
            'ipv4-address': [{'address': '10.10.20.1', 'mask': 24}],
          },
          {
            'interface': 'guest', 'up': true, 'proto': 'static',
            'ipv4-address': [{'address': '10.10.30.1', 'mask': 24}],
          },
          {
            'interface': 'wan', 'up': true, 'proto': 'dhcp',
            'ipv4-address': [{'address': '192.0.2.2', 'mask': 24}],
          },
        ],
      },
      'dhcpLeases': {
        'dhcp_leases': [
          {'ipaddr': '10.10.10.35', 'macaddr': '00:11:22:33:44:01'},
          {'ipaddr': '10.10.20.36', 'macaddr': '00:11:22:33:44:02'},
          {'ipaddr': '10.10.20.37', 'macaddr': '00:11:22:33:44:02'},
          {'ipaddr': '10.10.30.38', 'macaddr': '00:11:22:33:44:03'},
          {'ipaddr': '192.0.2.3', 'macaddr': '00:11:22:33:44:04'},
          {'ipaddr': '10.10.20.39', 'expires': -1},
        ],
      },
    };
    final groups = HomeNetwork.fromDashboard(data);
    expect(groups.map((g) => (g.network.name, g.leases)), [
      ('lan', 1), ('iot', 1), ('guest', 1),
    ]);
    expect(groups.first.network.matchesDashboard('10.10.20.36', data), isFalse);
    expect(groups[1].network.matchesDashboard('10.10.20.36', data), isTrue);
    expect(groups[1].network.matchesDashboard('10.10.20.256', data), isFalse);
  });

  test('missing RPC data does not make up networks or device counts', () {
    expect(HomeNetwork.fromDashboard(null), isEmpty);
    expect(HomeNetwork.fromDashboard({'interfaceDump': {}}), isEmpty);
  });

  testWidgets('Home shows measured traffic and stops marking old data live', (tester) async {
    final router = _HomeRouter();
    await tester.pumpWidget(ProviderScope(
      overrides: [appStateProvider.overrideWith((ref) => router)],
      child: const MaterialApp(home: HomeScreen()),
    ));
    await tester.pump();
    expect(find.text('Live internet traffic'), findsOneWidget);
    expect(find.text('8.00 Mb/s'), findsOneWidget);
    expect(find.text('1.00 Mb/s'), findsOneWidget);
    expect(find.text('Internet checks passed'), findsNothing);

    router.expire();
    await tester.pump();
    expect(find.text('Not live'), findsOneWidget);
    expect(find.text('8.00 Mb/s'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _HomeRouter extends AppState {
  _HomeRouter() : super.forTesting(
    apiService: MockApiService(),
    authService: MockAuthService(),
  );

  DateTime sampleTime = DateTime.now();

  @override
  bool get dashboardFetchIsFresh => true;

  @override
  List<TrafficSample> get wanTrafficSamples => [
    (at: sampleTime, received: 1000000, sent: 125000),
  ];

  void expire() {
    sampleTime = DateTime.now().subtract(const Duration(minutes: 1));
    notifyListeners();
  }
}
