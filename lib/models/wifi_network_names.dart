/// Actual configured access-point names, deduplicated across radios.
/// A logical network/subnet is never used as an SSID fallback.
List<String> wifiNetworkNames(Map<String, dynamic>? dashboard) {
  final names = <String>{};

  void add(Object? value) {
    if (value is String && value.isNotEmpty && value.trim().isNotEmpty) {
      names.add(value);
    }
  }

  final wireless = dashboard?['wireless'];
  if (wireless is Map) {
    for (final radio in wireless.values.whereType<Map>()) {
      final interfaces = radio['interfaces'];
      if (interfaces is! List) continue;
      for (final entry in interfaces.whereType<Map>()) {
        final config = entry['config'];
        final info = entry['iwinfo'];
        final mode = (config is Map ? config['mode'] : null) ??
            (info is Map ? info['mode'] : null);
        if (mode is! String || !{'ap', 'master'}.contains(mode.toLowerCase())) {
          continue;
        }
        add((config is Map ? config['ssid'] : null) ??
            (info is Map ? info['ssid'] : null));
      }
    }
  }

  final wirelessUci = dashboard?['uciWirelessConfig'];
  final values = wirelessUci is Map ? wirelessUci['values'] : null;
  if (values is Map) {
    for (final config in values.values.whereType<Map>()) {
      if (config['.type'] == 'wifi-iface' && config['mode'] == 'ap') {
        add(config['ssid']);
      }
    }
  }
  return names.toList(growable: false)..sort();
}
