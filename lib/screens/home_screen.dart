import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:luci_mobile/l10n/luci_localizations.dart';
import 'package:luci_mobile/models/app_failure.dart';
import 'package:luci_mobile/models/wifi_network_names.dart';
import 'package:luci_mobile/models/network_health.dart';
import 'package:luci_mobile/navigation/luci_tab.dart';
import 'package:luci_mobile/navigation/tab_bar_inset.dart';
import 'package:luci_mobile/screens/wireless_screen.dart';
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
    final networks = wifiNetworkNames(data);
    final system = data?['sysInfo'];
    final board = data?['boardInfo'];
    final name = board is Map ? board['hostname']?.toString() : null;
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
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(status, style: theme.textTheme.titleMedium?.copyWith(color: statusInk)),
                          if (lastRead != null)
                            Text(l10n.homeLastRead(
                              MaterialLocalizations.of(context).formatTimeOfDay(
                                TimeOfDay.fromDateTime(lastRead),
                              ),
                            ), style: theme.textTheme.bodySmall?.copyWith(color: statusInk)),
                        ],
                      ),
                    ),
                    if (session != null)
                      LuciAppBarAction(
                        sfSymbol: 'stethoscope',
                        materialIcon: Icons.network_ping,
                        tooltip: l10n.homeCheckConnection,
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const ConnectionCheckScreen()),
                        ),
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
                      LuciAppBarAction(
                        sfSymbol: 'arrow.up.left.and.arrow.down.right',
                        materialIcon: Icons.open_in_full,
                        tooltip: l10n.homeTrafficHistory,
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const _TrafficHistoryScreen()),
                        ),
                      ),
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
            const SizedBox(height: 14),
            _RouterVitals(system: system is Map ? system : null),
            const SizedBox(height: 14),
            if (networks.isNotEmpty)
              LuciHubTile(
                icon: Icons.wifi,
                title: l10n.wirelessNetworks,
                subtitle: networks.join(' · '),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const WirelessScreen(),
                )),
              ),
            LuciHubTile(
              icon: Icons.devices_outlined,
              title: l10n.homeDevices,
              subtitle: l10n.homeBrowseDevices,
              onTap: () => app.requestTab(LuciTab.clients),
            ),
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

}

class _RouterVitals extends StatelessWidget {
  const _RouterVitals({required this.system});
  final Map? system;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final raw = system?['load'];
    final load = raw is List ? raw.firstOrNull : null;
    final memory = system?['memory'];
    final total = memory is Map ? memory['total'] : null;
    final free = memory is Map ? (memory['available'] ?? memory['free']) : null;
    final seconds = system?['uptime'];
    final uptime = seconds is num && seconds.isFinite && seconds >= 0
        ? Duration(seconds: seconds.toInt())
        : null;
    final uptimeValue = uptime == null ? '—' : l10n.homeUptimeValue(
      uptime.inDays,
      uptime.inHours.remainder(24),
      uptime.inMinutes.remainder(60),
    );
    return _HomePanel(
      fill: colors.surfaceContainer,
      ink: colors.onSurface,
      child: LayoutBuilder(builder: (context, size) {
        final columns = MediaQuery.textScalerOf(context).scale(14) > 20 ? 1 : 3;
        final width = (size.maxWidth - (columns - 1) * 8) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 10,
          children: [
            for (final (label, value) in [
              (l10n.homeCpuLoad, load is num && load.isFinite && load >= 0
                  ? (load / 65536).toStringAsFixed(2) : '—'),
              (l10n.memory, total is num && total > 0 && free is num
                  ? '${((1 - free / total) * 100).clamp(0, 100).round()}%' : '—'),
              (l10n.uptime, uptimeValue),
            ])
              SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: Theme.of(context).textTheme.bodySmall),
                    Text(value, style: Theme.of(context).textTheme.titleMedium),
                  ],
                ),
              ),
          ],
        );
      }),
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
        value == null ? '—' : _displayRate(value! * 8 / 1000000),
        style: Theme.of(context).textTheme.titleLarge,
      ),
    ],
  );
}

String _displayRate(double mbps) => mbps >= 1
    ? '${mbps.toStringAsFixed(2)} Mb/s'
    : '${(mbps * 1000).toStringAsFixed(0)} kb/s';

class _TrafficHistoryScreen extends ConsumerStatefulWidget {
  const _TrafficHistoryScreen();

  @override
  ConsumerState<_TrafficHistoryScreen> createState() => _TrafficHistoryScreenState();
}

class _TrafficHistoryScreenState extends ConsumerState<_TrafficHistoryScreen> {
  int _minutes = 5;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final samples = ref.watch(appStateProvider).wanTrafficSamples;
    return Scaffold(
      appBar: LuciAppBar(title: l10n.homeTrafficHistory, showBack: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AdaptiveSegmentedControl(
            labels: [l10n.homeFiveMinutes, l10n.homeFifteenMinutes, l10n.homeOneHour],
            selectedIndex: [5, 15, 60].indexOf(_minutes),
            onValueChanged: (index) => setState(() => _minutes = [5, 15, 60][index]),
          ),
          const SizedBox(height: 18),
          if (samples.isEmpty) Text(l10n.homeAwaitingTraffic)
          else _TrafficChart(samples: samples, minutes: _minutes, last: samples.last.at, height: 290),
          const SizedBox(height: 12),
          Text(l10n.homeSessionHistory),
        ],
      ),
    );
  }
}

class _TrafficChart extends StatelessWidget {
  const _TrafficChart({required this.samples, required this.minutes, required this.last, this.height = 180});
  final List<TrafficSample> samples;
  final int minutes;
  final DateTime last;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final cutoff = last.subtract(Duration(minutes: minutes));
    final visible = samples.where((s) => !s.at.isBefore(cutoff)).toList();
    final start = visible.first.at;
    final span = math.max(1.0, last.difference(start).inMilliseconds / 1000);
    var peak = 0.01;
    final rx = <FlSpot>[];
    final tx = <FlSpot>[];
    DateTime? previous;
    for (final sample in visible) {
      if (previous != null && sample.at.difference(previous).inSeconds > 12) {
        rx.add(FlSpot.nullSpot);
        tx.add(FlSpot.nullSpot);
      }
      final x = sample.at.difference(start).inMilliseconds / 1000;
      final down = sample.received * 8 / 1000000;
      final up = sample.sent * 8 / 1000000;
      rx.add(FlSpot(x, down));
      tx.add(FlSpot(x, up));
      peak = math.max(peak, math.max(down, up));
      previous = sample.at;
    }

    final magnitude = math.pow(10, (math.log(peak) / math.ln10).floor()).toDouble();
    final ceiling = (peak / magnitude).ceilToDouble() * magnitude;
    final mbps = ceiling >= 1;
    final startLabel = DateFormat.Hm().format(start.toLocal());
    final endLabel = DateFormat.Hm().format(last.toLocal());
    return Semantics(
      label: l10n.homeTrafficChart,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(mbps ? 'Mb/s' : 'kb/s', style: Theme.of(context).textTheme.bodySmall),
          SizedBox(
            height: height,
            child: LineChart(LineChartData(
              minX: 0,
              maxX: span,
              minY: 0,
              maxY: ceiling,
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                bottomTitles: const AxisTitles(),
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 34,
                  interval: ceiling / 2,
                  getTitlesWidget: (value, _) => Text(
                    mbps ? value.toStringAsFixed(value < 10 && value != 0 ? 1 : 0) : (value * 1000).toStringAsFixed(0),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )),
              ),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: ceiling / 2,
                getDrawingHorizontalLine: (_) => FlLine(color: colors.outlineVariant),
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  maxContentWidth: 180,
                  getTooltipColor: (_) => colors.inverseSurface,
                  getTooltipItems: (spots) => [
                    for (final (index, spot) in spots.indexed)
                      LineTooltipItem(
                        '${index == 0 ? '${DateFormat.Hms().format(start.add(Duration(milliseconds: (spot.x * 1000).round())).toLocal())}\n' : ''}'
                        '${spot.barIndex == 0 ? l10n.download : l10n.upload} ${_displayRate(spot.y)}',
                        TextStyle(color: colors.onInverseSurface, fontSize: 12),
                      ),
                  ],
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: rx,
                  color: colors.primary,
                  dotData: FlDotData(show: visible.length == 1),
                  belowBarData: BarAreaData(show: true, color: colors.primary.withValues(alpha: 0.12)),
                  barWidth: 2.5,
                ),
                LineChartBarData(
                  spots: tx,
                  color: colors.tertiary,
                  dashArray: [6, 4],
                  dotData: FlDotData(show: visible.length == 1),
                  barWidth: 2,
                ),
              ],
            ), duration: Duration.zero),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 34),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text(startLabel), if (endLabel != startLabel) Text(endLabel)],
            ),
          ),
          Wrap(
            spacing: 14,
            children: [
              Text(l10n.download, style: TextStyle(color: colors.primary)),
              Text(l10n.upload, style: TextStyle(color: colors.tertiary)),
            ],
          ),
        ],
      ),
    );
  }
}
