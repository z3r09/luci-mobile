import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luci_mobile/services/router_address_probe.dart';
import 'package:luci_mobile/models/wifi_network_names.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('luci_mobile/network');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('uses a reported IPv4 Wi-Fi gateway and rejects unusable candidates', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'wifiGateway');
      return '192.0.2.1';
    });
    expect(await RouterAddressProbe.wifiGateway(), '192.0.2.1');
    messenger.setMockMethodCallHandler(channel, (_) async => '2001:db8::1');
    expect(await RouterAddressProbe.wifiGateway(), isNull);
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    expect(await RouterAddressProbe.wifiGateway(), isNull);
  });

  test('manual entry remains available when the platform has no gateway API', () async {
    expect(await RouterAddressProbe.wifiGateway(), isNull);
  });

  test('discovers arbitrary AP SSIDs, deduplicates radios and excludes uplink SSIDs', () {
    Map<String, Object> ap(String ssid, [String mode = 'ap']) => {
      'config': {'ssid': ssid, 'mode': mode},
    };
    expect(wifiNetworkNames({
      'wireless': {
        'radio0': {'interfaces': [ap('Workspace'), ap('Workshop')]},
        'radio1': {'interfaces': [ap('Workspace'), ap('Neighbor', 'sta')]},
      },
      'uciWirelessConfig': {
        'values': {
          'extra': {'.type': 'wifi-iface', 'mode': 'ap', 'ssid': 'Temporary'},
          'disabled': {'.type': 'wifi-iface', 'mode': 'ap', 'ssid': 'Studio'},
        },
      },
    }), ['Studio', 'Temporary', 'Workshop', 'Workspace']);
    expect(wifiNetworkNames({'interfaceDump': {'interface': []}}), isEmpty);
  });
}
