/// Read-only projection of the dashboard's netifd and LuCI device data.
class NetworkHealth {
  NetworkHealth(Map<String, dynamic>? dashboard)
    : fetchedAt = dashboard?['fetchedAt'] as DateTime?,
      _devices = dashboard?['networkDevices'] is Map
          ? dashboard!['networkDevices'] as Map
          : const {},
      interfaces = _readInterfaces(dashboard?['interfaceDump']);

  final DateTime? fetchedAt;
  final Map _devices;
  final List<HealthInterface> interfaces;

  // LuCI nests hardware fields under link. The reviewer fixture and some
  // network.device responses expose them at the top level.
  Object? _linkField(String? device, String field) {
    final details = _devices[device];
    if (details is! Map) return null;
    final link = details['link'];
    return (link is Map ? link[field] : null) ?? details[field];
  }

  bool? carrierFor(String? device) => switch (_linkField(device, 'carrier')) {
    true || 1 => true,
    false || 0 => false,
    _ => null,
  };

  String? linkSpeedFor(String? device) {
    final speed = num.tryParse(_linkField(device, 'speed').toString());
    // Some drivers report -1 as an unsigned 32-bit value.
    if (speed == null || !speed.isFinite || speed <= 0 || speed >= 0xffffffff) {
      return null;
    }
    return '$speed Mb/s';
  }

  static List<HealthInterface> _readInterfaces(Object? dump) {
    final entries = dump is Map ? dump['interface'] : null;
    if (entries is! List) return const [];
    return [
      for (final entry in entries.whereType<Map>())
        if (entry['interface'] is String && entry['interface'] != 'loopback')
          HealthInterface(entry),
    ];
  }
}

class HealthInterface {
  HealthInterface(Map entry)
    : name = entry['interface'] as String,
      device = (entry['device'] ?? entry['l3_device'])?.toString(),
      up = entry['up'] == true,
      routes = _defaultRoutes(entry['route']);

  final String name;
  final String? device;
  final bool up;
  final List<({bool ipv6, String? gateway})> routes;

  static List<({bool ipv6, String? gateway})> _defaultRoutes(Object? routes) {
    if (routes is! List) return const [];
    return [
      for (final route in routes.whereType<Map>())
        if (route['mask']?.toString() == '0' &&
            (route['target'] == '0.0.0.0' || route['target'] == '::'))
          (
            ipv6: route['target'] == '::',
            gateway: switch (route['nexthop']) {
              final String value
                  when value.isNotEmpty &&
                      value != '0.0.0.0' &&
                      value != '::' =>
                value,
              _ => null,
            },
          ),
    ];
  }
}
