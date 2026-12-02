import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:luci_mobile/design/luci_design_system.dart';
import 'package:luci_mobile/l10n/failure_text.dart';
import 'package:luci_mobile/l10n/luci_localizations.dart';
import 'package:luci_mobile/models/app_failure.dart';
import 'package:luci_mobile/models/network_health.dart';
import 'package:luci_mobile/screens/diagnostics_screen.dart';
import 'package:luci_mobile/screens/interfaces_screen.dart';
import 'package:luci_mobile/state/app_state_provider.dart';
import 'package:luci_mobile/widgets/luci_app_bar.dart';
import 'package:luci_mobile/widgets/luci_hub_tile.dart';
import 'package:luci_mobile/widgets/platform_ui/platform_ui.dart';

class NetworkHealthScreen extends ConsumerWidget {
  const NetworkHealthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    final health = NetworkHealth(state.dashboardData);
    final fetchedAt = health.fetchedAt?.toLocal();
    final failure = state.appFailure;
    final refreshFailed = failure?.kind == AppFailureKind.fetch;
    final routes = [
      for (final interface in health.interfaces)
        if (interface.up)
          for (final route in interface.routes)
            (interface: interface, ipv6: route.ipv6, gateway: route.gateway),
    ];
    final material = MaterialLocalizations.of(context);
    final grouped = PlatformUiCapabilities.isIOS
        ? CupertinoColors.systemGroupedBackground.resolveFrom(context)
        : null;

    return Scaffold(
      backgroundColor: grouped,
      appBar: LuciAppBar(
        title: l10n.networkHealth,
        showBack: true,
        actions: [
          IconButton(
            onPressed: state.isDashboardLoading
                ? null
                : state.fetchDashboardData,
            icon: const Icon(Icons.refresh),
            tooltip: l10n.networkHealthRefresh,
          ),
        ],
      ),
      body: AdaptiveRefreshIndicator(
        onRefresh: state.fetchDashboardData,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: LuciSpacing.lg),
          children: [
            if (state.isDashboardLoading)
              const Center(child: AdaptiveProgressIndicator()),
            if (fetchedAt != null || refreshFailed)
              Padding(
                padding: const EdgeInsets.all(LuciSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (fetchedAt != null)
                      Text(
                        l10n.networkHealthSnapshot(
                          material.formatShortDate(fetchedAt),
                          material.formatTimeOfDay(
                            TimeOfDay.fromDateTime(fetchedAt),
                          ),
                        ),
                      ),
                    if (refreshFailed && failure != null)
                      Text(
                        appFailureText(context, failure),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
            LuciSectionHeader(l10n.networkHealthRoutes),
            LuciHubSection(
              tiles: [
                if (routes.isEmpty)
                  ListTile(
                    title: Text(
                      health.interfaces.isEmpty
                          ? l10n.noDataAvailable
                          : l10n.networkHealthNoRoute,
                    ),
                  ),
                for (final route in routes)
                  LuciHubTile(
                    icon: Icons.route_outlined,
                    title:
                        '${route.ipv6 ? 'IPv6' : 'IPv4'} · ${route.interface.name}',
                    subtitle: [
                      if (route.gateway case final gateway?)
                        '${l10n.gateway}: $gateway',
                      _linkSummary(context, health, route.interface),
                    ].join(' · '),
                    onTap: () => _openInterface(context, route.interface.name),
                  ),
                LuciHubTile(
                  icon: Icons.network_ping,
                  title: l10n.diagnostics,
                  subtitle: l10n.diagnosticsHubSubtitle,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const DiagnosticsScreen(),
                    ),
                  ),
                ),
              ],
            ),
            if (health.interfaces.isNotEmpty) ...[
              LuciSectionHeader(l10n.interfaces),
              LuciHubSection(
                tiles: [
                  for (final interface in health.interfaces)
                    LuciHubTile(
                      icon: Icons.lan_outlined,
                      title: interface.name,
                      subtitle: _linkSummary(context, health, interface),
                      onTap: () => _openInterface(context, interface.name),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _linkSummary(
    BuildContext context,
    NetworkHealth health,
    HealthInterface interface,
  ) {
    final l10n = context.l10n;
    return [
      interface.up ? l10n.up : l10n.down,
      ?interface.device,
      if (health.carrierFor(interface.device) case final carrier?)
        carrier ? l10n.networkHealthLinkUp : l10n.networkHealthLinkDown,
      ?health.linkSpeedFor(interface.device),
    ].join(' · ');
  }

  void _openInterface(BuildContext context, String name) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            InterfacesScreen(scrollToInterface: name, showBack: true),
      ),
    );
  }
}
