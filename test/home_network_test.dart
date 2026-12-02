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
}
