import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luci_mobile/models/app_failure.dart';
import 'package:luci_mobile/models/network_health.dart';
import 'package:luci_mobile/screens/network_health_screen.dart';
import 'package:luci_mobile/screens/network_screen.dart';
import 'package:luci_mobile/services/mock_api_service.dart';
import 'package:luci_mobile/services/mock_auth_service.dart';
import 'package:luci_mobile/state/app_state.dart';
import 'package:luci_mobile/state/app_state_provider.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('reads actual default routes and keeps link state independent', () {
    final health = NetworkHealth({
      'interfaceDump': {
        'interface': [
          {'interface': 'loopback'},
          {
            'interface': 'guest',
            'up': true,
            'device': 'br-guest',
            'route': [
              {'target': '192.168.20.0', 'mask': 24, 'nexthop': '192.168.1.1'},
            ],
          },
          {
            'interface': 'uplink',
            'up': true,
            'device': 'wan',
            'route': [
              {'target': '0.0.0.0', 'mask': 0, 'nexthop': '192.168.1.1'},
              {'target': '::', 'mask': '0', 'nexthop': 'fe80::1'},
            ],
          },
        ],
      },
      'networkDevices': {
        'wan': {
          'link': {'carrier': false, 'speed': 1000},
        },
        'unused': {
          'link': {'carrier': 0, 'speed': 0xffffffff},
        },
      },
    });

    expect(health.interfaces.map((entry) => entry.name), ['guest', 'uplink']);
    expect(health.interfaces.first.routes, isEmpty);
    expect(health.interfaces.last.routes, [
      (ipv6: false, gateway: '192.168.1.1'),
      (ipv6: true, gateway: 'fe80::1'),
    ]);
    expect(health.carrierFor('wan'), isFalse);
    expect(health.carrierFor('br-guest'), isNull);
    expect(health.linkSpeedFor('wan'), '1000 Mb/s');
    expect(health.carrierFor('unused'), isFalse);
    expect(health.linkSpeedFor('unused'), isNull);
  });

  test('handles unavailable data and default routes without a gateway', () {
    expect(NetworkHealth(null).interfaces, isEmpty);
    final health = NetworkHealth({
      'interfaceDump': {
        'interface': [
          null,
          {'up': true},
          {
            'interface': 'pppoe',
            'l3_device': 'pppoe-wan',
            'route': [
              {'target': '0.0.0.0', 'mask': 0, 'nexthop': '0.0.0.0'},
            ],
          },
        ],
      },
    });

    final interface = health.interfaces.single;
    expect(interface.device, 'pppoe-wan');
    expect(interface.routes.single.gateway, isNull);
  });

  testWidgets(
    'opens Network Health and keeps the snapshot on refresh failure',
    (tester) async {
      final router = _Router();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appStateProvider.overrideWith((ref) => router)],
          child: const MaterialApp(home: NetworkScreen()),
        ),
      );
      await tester.tap(find.text('Network Health'));
      await tester.pumpAndSettle();

      expect(find.text('IPv4 · wan'), findsOneWidget);
      expect(find.textContaining('Last read'), findsOneWidget);
      expect(find.textContaining('No link'), findsWidgets);

      expect(find.text('Interfaces'), findsNothing);
      expect(find.text('Diagnostics'), findsNothing);
      await tester.tap(find.text('IPv4 · wan'));
      await tester.pumpAndSettle();
      expect(find.byType(NetworkHealthScreen), findsOneWidget);

      await tester.tap(find.byTooltip('Refresh network health'));
      await tester.pumpAndSettle();

      expect(router.refreshes, 1);
      expect(find.text('IPv4 · wan'), findsOneWidget);
      expect(find.textContaining('Last read'), findsOneWidget);
    },
  );
}

class _Router extends AppState {
  _Router()
    : super.forTesting(
        apiService: MockApiService(),
        authService: MockAuthService(),
      );

  int refreshes = 0;

  @override
  Map<String, dynamic>? get dashboardData => {
    'fetchedAt': DateTime(2026, 11, 1, 10),
    'interfaceDump': {
      'interface': [
        {
          'interface': 'wan',
          'device': 'wan',
          'up': true,
          'route': [
            {'target': '0.0.0.0', 'mask': 0, 'nexthop': '192.168.1.1'},
          ],
        },
      ],
    },
    'networkDevices': {
      'wan': {'carrier': false},
    },
  };

  @override
  AppFailure? get appFailure =>
      refreshes == 0 ? null : const AppFailure(AppFailureKind.fetch);

  @override
  Future<void> fetchDashboardData({bool isRetryAfterFallback = false}) async {
    refreshes++;
    notifyListeners();
  }
}
