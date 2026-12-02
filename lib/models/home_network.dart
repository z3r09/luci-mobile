/// A DHCP lease can identify a network without proving a device is online.
class HomeNetwork {
  HomeNetwork(this.name, this.network, this.prefix);

  final String name;
  final int network;
  final int prefix;

  int get _mask => (0xffffffff << (32 - prefix)) & 0xffffffff;

  bool contains(String ip) {
    final address = _ipv4(ip);
    return address != null && (address & _mask) == (network & _mask);
  }

  static List<({HomeNetwork network, int leases})> fromDashboard(
    Map<String, dynamic>? dashboard,
  ) {
    final dhcp = dashboard?['dhcpLeases'];
    final leases = dhcp is Map ? dhcp['dhcp_leases'] : null;
    if (leases is! List) return const [];
    final networks = _networks(dashboard);
    final groups = <String, ({HomeNetwork network, Set<String> devices})>{};
    for (final network in networks) {
      groups.putIfAbsent(network.name, () => (network: network, devices: {}));
    }
    for (final lease in leases.whereType<Map>()) {
      if (lease['expires'] is num && (lease['expires'] as num) < 0) continue;
      final address = lease['ipaddr']?.toString() ?? '';
      final network = networks.where((item) => item.contains(address)).firstOrNull;
      if (network == null) continue;
      final identity = lease['macaddr']?.toString().toLowerCase();
      groups[network.name]!.devices.add(
        identity == null || identity.isEmpty ? address : identity,
      );
    }
    final result = [
      for (final group in groups.values)
        if (group.devices.isNotEmpty)
          (network: group.network, leases: group.devices.length),
    ];
    final order = {'lan': 0, 'iot': 1, 'guest': 2};
    result.sort((a, b) {
      final rank = (order[a.network.name] ?? 3).compareTo(order[b.network.name] ?? 3);
      return rank == 0 ? a.network.name.compareTo(b.network.name) : rank;
    });
    return result;
  }

  bool matchesDashboard(String ip, Map<String, dynamic>? dashboard) =>
      _networks(dashboard).where((network) => network.contains(ip)).firstOrNull?.name == name;

  static List<HomeNetwork> _networks(Map<String, dynamic>? dashboard) {
    final dump = dashboard?['interfaceDump'];
    final interfaces = dump is Map ? dump['interface'] : null;
    if (interfaces is! List) return const [];

    final networks = <HomeNetwork>[];
    for (final entry in interfaces.whereType<Map>()) {
      final name = entry['interface'];
      final addresses = entry['ipv4-address'];
      if (name is! String || name == 'loopback' || entry['up'] != true ||
          entry['proto'] == 'dhcp' || addresses is! List) {
        continue;
      }
      for (final row in addresses.whereType<Map>()) {
        final prefix = int.tryParse(row['mask'].toString());
        final address = _ipv4(row['address']?.toString() ?? '');
        if (prefix != null && prefix >= 1 && prefix <= 32 && address != null) {
          networks.add(HomeNetwork(name, address, prefix));
        }
      }
    }
    networks.sort((a, b) => b.prefix.compareTo(a.prefix));
    return networks;
  }

  static int? _ipv4(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return null;
    var address = 0;
    for (final part in parts) {
      if (!RegExp(r'^[0-9]{1,3}$').hasMatch(part)) return null;
      final octet = int.parse(part);
      if (octet > 255) return null;
      address = (address << 8) | octet;
    }
    return address;
  }
}
