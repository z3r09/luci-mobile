import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:luci_mobile/l10n/luci_localizations.dart';
import 'package:luci_mobile/models/network_health.dart';
import 'package:luci_mobile/screens/diagnostics_screen.dart';
import 'package:luci_mobile/services/diagnostics_service.dart';
import 'package:luci_mobile/state/app_state_provider.dart';
import 'package:luci_mobile/state/router_session.dart';
import 'package:luci_mobile/widgets/luci_app_bar.dart';
import 'package:luci_mobile/widgets/luci_hub_tile.dart';
import 'package:luci_mobile/widgets/platform_ui/platform_ui.dart';

enum CheckOutcome { passed, failed, unavailable }

typedef ConnectionCheckResult = ({
  DateTime at,
  CheckOutcome gateway,
  CheckOutcome internet,
  CheckOutcome dns,
});

final connectionCheckProvider =
    NotifierProvider<ConnectionCheckNotifier, ConnectionCheckResult?>(
      ConnectionCheckNotifier.new,
    );

class ConnectionCheckNotifier extends Notifier<ConnectionCheckResult?> {
  @override
  ConnectionCheckResult? build() {
    ref.watch(sessionProvider);
    return null;
  }

  Future<void> run() async {
    final session = ref.read(sessionProvider);
    final service = ref.read(diagnosticsServiceProvider);
    if (session == null || service == null) return;
    state = null;
    final health = NetworkHealth(ref.read(appStateProvider).dashboardData);
    final gateways = [
      for (final interface in health.interfaces)
        if (interface.up)
          for (final route in interface.routes)
            if (!route.ipv6 && route.gateway != null) route.gateway!,
    ];
    final gateway = gateways.isEmpty ? CheckOutcome.unavailable :
        await _check(service, session, DiagnosticTool.ping, gateways.first);
    if (ref.read(sessionProvider) != session) return;
    final internet = await _check(service, session, DiagnosticTool.ping, '1.1.1.1');
    if (ref.read(sessionProvider) != session) return;
    final dns = await _check(service, session, DiagnosticTool.nslookup, 'openwrt.org');
    if (ref.read(sessionProvider) != session) return;
    state = (at: DateTime.now(), gateway: gateway, internet: internet, dns: dns);
  }

  Future<CheckOutcome> _check(
    DiagnosticsService service,
    RouterSession session,
    DiagnosticTool tool,
    String target,
  ) async {
    // The gateway comes from the router, but still has to be an IPv4 address
    // before it can be passed to an argv-based diagnostic.
    if (tool == DiagnosticTool.ping &&
        !RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(target)) {
      return CheckOutcome.unavailable;
    }
    try {
      final result = await service.run(session, tool, target);
      if (result.exitCode < 0) return CheckOutcome.unavailable;
      return result.succeeded ? CheckOutcome.passed : CheckOutcome.failed;
    } catch (_) {
      return CheckOutcome.unavailable;
    }
  }
}

class ConnectionCheckScreen extends ConsumerStatefulWidget {
  const ConnectionCheckScreen({super.key});

  @override
  ConsumerState<ConnectionCheckScreen> createState() => _ConnectionCheckScreenState();
}

class _ConnectionCheckScreenState extends ConsumerState<ConnectionCheckScreen> {
  bool _running = false;

  Future<void> _run() async {
    if (_running) return;
    setState(() => _running = true);
    try {
      await ref.read(connectionCheckProvider.notifier).run();
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final result = ref.watch(connectionCheckProvider);
    final enabled = ref.watch(sessionProvider) != null;
    return Scaffold(
      appBar: LuciAppBar(title: l10n.homeCheckConnection, showBack: true),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.homeProbeDescription),
                const SizedBox(height: 12),
                AdaptiveButton(
                  onPressed: enabled && !_running ? _run : null,
                  label: l10n.homeRunChecks,
                ),
                if (_running) const AdaptiveProgressIndicator(),
              ],
            ),
          ),
          if (result != null)
            LuciHubSection(tiles: [
              _result(context, l10n.gateway, result.gateway),
              _result(context, l10n.homePublicPing, result.internet),
              _result(context, l10n.homeDnsLookup, result.dns),
            ]),
          LuciHubSection(tiles: [
            LuciHubTile(
              icon: Icons.network_ping,
              title: l10n.diagnostics,
              subtitle: l10n.diagnosticsHubSubtitle,
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const DiagnosticsScreen(),
              )),
            ),
          ]),
        ],
      ),
    );
  }

  LuciHubTile _result(BuildContext context, String title, CheckOutcome result) {
    final l10n = context.l10n;
    return LuciHubTile(
      icon: switch (result) {
        CheckOutcome.passed => Icons.check_circle_outline,
        CheckOutcome.failed => Icons.error_outline,
        CheckOutcome.unavailable => Icons.help_outline,
      },
      title: title,
      subtitle: switch (result) {
        CheckOutcome.passed => l10n.homeCheckPassed,
        CheckOutcome.failed => l10n.homeCheckFailed,
        CheckOutcome.unavailable => l10n.homeCheckUnavailable,
      },
    );
  }
}
