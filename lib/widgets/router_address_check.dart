import 'package:material_ui/material_ui.dart';

import 'package:luci_mobile/l10n/luci_localizations.dart';
import 'package:luci_mobile/services/router_address_probe.dart';
import 'package:luci_mobile/utils/url_parser.dart';
import 'package:luci_mobile/widgets/platform_ui/platform_ui.dart';

class RouterAddressCheck extends StatefulWidget {
  const RouterAddressCheck({
    super.key,
    required this.controller,
    this.suggestedGateway,
  });

  final TextEditingController controller;
  final String? suggestedGateway;

  @override
  State<RouterAddressCheck> createState() => _RouterAddressCheckState();
}

class _RouterAddressCheckState extends State<RouterAddressCheck> {
  bool _checking = false;
  String? _checked;
  RouterAddressResult? _result;

  Future<void> _check(String input) async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _result = null;
    });
    final result = await RouterAddressProbe.check(UrlParser.parse(input));
    if (!mounted) return;
    setState(() {
      _checking = false;
      _checked = input;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        final input = value.text.trim();
        final result = _checked == input ? _result : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.suggestedGateway != null && input == widget.suggestedGateway)
              Text(l10n.wifiGatewaySuggested),
            AdaptiveButton(
              label: _checking ? l10n.loading : l10n.checkRouterAddress,
              onPressed: _checking || !UrlParser.parse(input).isValid
                  ? null
                  : () => _check(input),
              style: AdaptiveButtonStyle.plain,
            ),
            if (result != null)
              Semantics(
                liveRegion: true,
                child: Text(switch (result) {
                  RouterAddressResult.found => l10n.routerAddressFound,
                  RouterAddressResult.notLuci => l10n.routerAddressNotLuci,
                  RouterAddressResult.unreachable => l10n.routerAddressUnreachable,
                  RouterAddressResult.certificate => l10n.routerAddressCertificate,
                }),
              ),
          ],
        );
      },
    );
  }
}
