import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:luci_mobile/utils/url_parser.dart';

enum RouterAddressResult { found, notLuci, unreachable, certificate }

class RouterAddressProbe {
  const RouterAddressProbe._();

  static const _channel = MethodChannel('luci_mobile/network');
  static const _timeout = Duration(seconds: 4);

  static Future<String?> wifiGateway() async {
    try {
      final value = await _channel.invokeMethod<String>('wifiGateway');
      if (value == null || InternetAddress.tryParse(value)?.type != InternetAddressType.IPv4) {
        return null;
      }
      return value;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Checks the LuCI page without sending credentials or following redirects
  /// to a different host. The login flow owns self-signed certificate trust.
  static Future<RouterAddressResult> check(ParsedUrl address) async {
    if (!address.isValid) return RouterAddressResult.unreachable;
    final client = HttpClient()
      ..connectionTimeout = _timeout
      ..findProxy = (_) => 'DIRECT';
    try {
      return await _check(client, Uri.parse(address.displayUrl).resolve('/cgi-bin/luci/'))
          .timeout(_timeout);
    } on HandshakeException {
      return RouterAddressResult.certificate;
    } on SocketException {
      return RouterAddressResult.unreachable;
    } on HttpException {
      return RouterAddressResult.unreachable;
    } on TimeoutException {
      return RouterAddressResult.unreachable;
    } finally {
      client.close(force: true);
    }
  }

  static Future<RouterAddressResult> _check(HttpClient client, Uri uri) async {
    for (var redirects = 0; redirects < 3; redirects++) {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      final response = await request.close();
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (response.isRedirect && location != null) {
        final next = uri.resolve(location);
        if (next.host != uri.host ||
            (next.scheme != 'https' && next.scheme != 'http') ||
            (uri.scheme == 'https' && next.scheme != 'https')) {
          return RouterAddressResult.notLuci;
        }
        unawaited(response.drain<void>());
        uri = next;
        continue;
      }

      final body = <int>[];
      await for (final bytes in response) {
        final remaining = 65536 - body.length;
        body.addAll(bytes.take(remaining));
        if (body.length >= 65536) break;
      }
      final html = utf8.decode(body, allowMalformed: true).toLowerCase();
      return html.contains('luci_username') ||
              (html.contains('luci-static/') && html.contains('/cgi-bin/luci'))
          ? RouterAddressResult.found
          : RouterAddressResult.notLuci;
    }
    return RouterAddressResult.notLuci;
  }
}
