import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:luci_mobile/l10n/luci_localizations.dart';
import 'package:luci_mobile/models/app_failure.dart';
import 'package:luci_mobile/models/home_network.dart';
import 'package:luci_mobile/models/network_health.dart';
import 'package:luci_mobile/navigation/luci_tab.dart';
import 'package:luci_mobile/navigation/tab_bar_inset.dart';
import 'package:luci_mobile/screens/clients_screen.dart';
import 'package:luci_mobile/screens/connection_check_screen.dart';
import 'package:luci_mobile/screens/manage_routers_screen.dart';
import 'package:luci_mobile/services/throughput_service.dart';
import 'package:luci_mobile/state/app_state_provider.dart';
import 'package:luci_mobile/widgets/luci_app_bar.dart';
import 'package:luci_mobile/widgets/luci_hub_tile.dart';
import 'package:luci_mobile/widgets/platform_ui/platform_ui.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _minutes = 5;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 5), (_) => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(appStateProvider);
      if (!state.dashboardFetchIsFresh) unawaited(state.fetchDashboardData());
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appStateProvider);
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final data = app.dashboardData;
    final health = NetworkHealth(data);
    final session = ref.watch(sessionProvider);
    final result = ref.watch(connectionCheckProvider);
    final lastRead = health.fetchedAt?.toLocal();
    final failed = app.appFailure?.kind == AppFailureKind.fetch;
    final now = DateTime.now();
    final samples = app.wanTrafficSamples;
    final last = samples.lastOrNull;
    final live = last != null && !failed &&
        now.difference(last.at) < const Duration(seconds: 12);
    final reachable = lastRead != null || live;
    final checked = result != null &&
        now.difference(result.at) < const Duration(minutes: 5);
    final groups = HomeNetwork.fromDashboard(data);
    final board = data?['boardInfo'];
    final name = board is Map ? board['hostname']?.toString() : null;
    final route = health.interfaces.where((i) => i.up && i.routes.isNotEmpty).firstOrNull;
    final status = failed
        ? l10n.homeRefreshFailed
        : checked && result.internet == CheckOutcome.passed &&
                result.dns == CheckOutcome.passed
            ? l10n.homeInternetVerified
            : checked && result.dns == CheckOutcome.failed
                ? l10n.homeNameLookupFailed
                : checked && result.internet == CheckOutcome.failed
                    ? l10n.homePublicPingFailed
                    : reachable ? l10n.homeRouterResponded : l10n.homeWaiting;
    final hasWarning = failed || (checked &&
        (result.dns == CheckOutcome.failed || result.internet == CheckOutcome.failed));
    final statusColor = hasWarning ? colors.errorContainer : colors.primaryContainer;
    final statusInk = hasWarning ? colors.onErrorContainer : colors.onPrimaryContainer;

    return Scaffold(
      appBar: LuciAppBar(
        title: name == null || name.isEmpty ? l10n.homeTitle : name,
        actions: [
          LuciAppBarAction(
            sfSymbol: 'point.3.connected.trianglepath.dotted',
            materialIcon: Icons.router_outlined,
            tooltip: l10n.manageRouters,
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const ManageRoutersScreen(),
            )),
          ),
        ],
      ),
      body: AdaptiveRefreshIndicator(
        onRefresh: app.fetchDashboardData,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + TabBarInset.of(context)),
          children: [
            Semantics(
              liveRegion: true,
              child: _HomePanel(
                fill: statusColor,
                ink: statusInk,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(status, style: theme.textTheme.headlineSmall?.copyWith(color: statusInk)),
                    const SizedBox(height: 6),
                    Text(
                      checked
                          ? l10n.homeCheckDetail
                          : route == null ? l10n.homeNoUplink : l10n.homeUplinkReported,
                      style: TextStyle(color: statusInk),
                    ),
                    if (lastRead != null) ...[
                      const SizedBox(height: 4),
                      Text(l10n.homeLastRead(
                        MaterialLocalizations.of(context).formatTimeOfDay(
                          TimeOfDay.fromDateTime(lastRead),
                        ),
                      ), style: theme.textTheme.bodySmall?.copyWith(color: statusInk)),
                    ],
                    if (session != null)
                      AdaptiveButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const ConnectionCheckScreen()),
                        ),
                        label: l10n.homeCheckConnection,
                        style: AdaptiveButtonStyle.plain,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            _HomePanel(
              fill: colors.surfaceContainerHigh,
              ink: colors.onSurface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(l10n.homeLiveTraffic, style: theme.textTheme.titleLarge)),
                      Text(live ? l10n.homeLive : l10n.homeNotLive),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _TrafficRate(label: l10n.download, value: live ? last.received : null, color: colors.primary)),
                      Expanded(child: _TrafficRate(label: l10n.upload, value: live ? last.sent : null, color: colors.tertiary)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (samples.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Text(l10n.homeAwaitingTraffic),
                    )
                  else
                    _TrafficChart(samples: samples, minutes: _minutes, last: last!.at),
                  const SizedBox(height: 8),
                  Text(l10n.homeSessionHistory, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 10),
                  AdaptiveSegmentedControl(
                    labels: [l10n.homeFiveMinutes, l10n.homeFifteenMinutes, l10n.homeOneHour],
                    selectedIndex: [5, 15, 60].indexOf(_minutes),
                    onValueChanged: (index) => setState(() => _minutes = [5, 15, 60][index]),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(l10n.homeDevices, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(l10n.homeLeasesHint, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            if (groups.isEmpty)
              LuciHubTile(
                icon: Icons.devices_outlined,
                title: l10n.homeDevices,
                subtitle: l10n.homeBrowseDevices,
                onTap: () => app.requestTab(LuciTab.clients),
              )
            else
              LayoutBuilder(builder: (context, constraints) {
                final span = MediaQuery.textScalerOf(context).scale(14) > 19 ||
                    constraints.maxWidth < 300 ? 1 : 3;
                final width = (constraints.maxWidth - (span - 1) * 8) / span;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final group in groups)
                      SizedBox(
                        width: width,
                        child: _DeviceGroup(
                          icon: switch (group.network.name.toLowerCase()) {
                            'lan' => Icons.home_outlined,
                            'iot' => Icons.devices_other_outlined,
                            'guest' => Icons.people_outline,
                            _ => Icons.device_hub_outlined,
                          },
                          title: _networkLabel(context, group.network.name),
                          count: group.leases,
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => ClientsScreen(
                              network: group.network,
                              groupTitle: _networkLabel(context, group.network.name),
                            ),
                          )),
                        ),
                      ),
                  ],
                );
              }),
            if (app.isDashboardLoading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: AdaptiveProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }

  String _networkLabel(BuildContext context, String name) => switch (name.toLowerCase()) {
    'lan' => context.l10n.homeTitle,
    'iot' => context.l10n.homeSmartDevices,
    'guest' => context.l10n.homeGuests,
    _ => name,
  };
}

class _DeviceGroup extends StatelessWidget {
  const _DeviceGroup({required this.icon, required this.title, required this.count, required this.onTap});

  final IconData icon;
  final String title;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shape = BorderRadius.circular(16);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      borderRadius: shape,
      child: InkWell(
        onTap: onTap,
        borderRadius: shape,
        child: Semantics(
          label: context.l10n.homeLeaseCount(count),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(height: 4),
                Text('$count', style: theme.textTheme.titleLarge),
                Text(title, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomePanel extends StatelessWidget {
  const _HomePanel({required this.fill, required this.ink, required this.child});
  final Color fill;
  final Color ink;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(22)),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: ink),
        child: child,
      ),
    ),
  );
}

class _TrafficRate extends StatelessWidget {
  const _TrafficRate({required this.label, required this.value, required this.color});
  final String label;
  final double? value;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(color: color)),
      Text(
        value == null ? '—' : '${(value! * 8 / 1000000).toStringAsFixed(2)} Mb/s',
        style: Theme.of(context).textTheme.titleLarge,
      ),
    ],
  );
}

class _TrafficChart extends StatelessWidget {
  const _TrafficChart({required this.samples, required this.minutes, required this.last});
  final List<TrafficSample> samples;
  final int minutes;
  final DateTime last;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final cutoff = last.subtract(Duration(minutes: minutes));
    final visible = samples.where((s) => !s.at.isBefore(cutoff)).toList();
    var peak = 1.0;
    final rx = <FlSpot>[];
    final tx = <FlSpot>[];
    DateTime? previous;
    for (final sample in visible) {
      final gap = previous != null && sample.at.difference(previous).inSeconds > 12;
      if (gap) {
        rx.add(FlSpot.nullSpot);
        tx.add(FlSpot.nullSpot);
      }
      final x = sample.at.difference(cutoff).inMilliseconds / 1000;
      final down = sample.received * 8 / 1000000;
      final up = sample.sent * 8 / 1000000;
      rx.add(FlSpot(x, down));
      tx.add(FlSpot(x, up));
      peak = math.max(peak, math.max(down, up));
      previous = sample.at;
    }

    return Semantics(
      label: context.l10n.homeTrafficChart,
      child: SizedBox(
        height: 130,
        child: LineChart(LineChartData(
          minX: 0,
          maxX: minutes * 60.0,
          minY: 0,
          maxY: peak * 1.08,
          borderData: FlBorderData(show: false),
          titlesData: const FlTitlesData(show: false),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: peak / 2,
            getDrawingHorizontalLine: (_) => FlLine(color: colors.outlineVariant),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: rx,
              color: colors.primary,
              dotData: FlDotData(show: rx.length == 1),
              barWidth: 3,
            ),
            LineChartBarData(
              spots: tx,
              color: colors.tertiary,
              dashArray: [6, 4],
              dotData: FlDotData(show: tx.length == 1),
              barWidth: 2,
            ),
          ],
        ), duration: Duration.zero),
      ),
    );
  }
}
