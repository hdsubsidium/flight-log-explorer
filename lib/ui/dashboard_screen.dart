import 'dart:async';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../data/bundled_flight_logs.dart';
import '../domain/flight_log.dart';
import '../playback/playback_controller.dart';
import '../util/duration_format.dart';
import 'theme.dart';
import 'widgets/mission_sidebar.dart';
import 'widgets/playback_bar.dart';
import 'widgets/telemetry_chart.dart';
import 'widgets/warning_banner.dart';

export 'widgets/telemetry_chart.dart';

/// The ground-station dashboard: mission panel, multi-channel chart, transport
/// bar. Purely a viewer for pre-recorded, simulated logs.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.logs,
    this.loadFailures = const [],
    this.initialIndex = 0,
  });

  final List<FlightLog> logs;
  final List<LogLoadFailure> loadFailures;

  /// Log shown on first build; out-of-range values fall back to the first log.
  final int initialIndex;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final PlaybackController _controller;
  late int _selected;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    assert(widget.logs.isNotEmpty, 'DashboardScreen needs at least one log');
    _selected = widget.initialIndex.clamp(0, widget.logs.length - 1);
    _controller = PlaybackController(widget.logs[_selected])
      ..addListener(_handleChange);
  }

  void _handleChange() {
    _syncTimer();
    if (mounted) setState(() {});
  }

  void _syncTimer() {
    if (_controller.isPlaying) {
      _timer ??= Timer.periodic(const Duration(milliseconds: 50), (_) {
        _controller.tick(const Duration(milliseconds: 50));
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _selectLog(int index) {
    if (index == _selected || index < 0 || index >= widget.logs.length) return;
    setState(() => _selected = index);
    _controller.loadLog(widget.logs[index]);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.removeListener(_handleChange);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.logs.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('No sample flight logs are available.')),
      );
    }

    final log = _controller.log;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): _controller.toggle,
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _controller.stepBy(const Duration(seconds: 1)),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _controller.stepBy(const Duration(seconds: -1)),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Column(
            children: [
              _Header(
                logs: widget.logs,
                selected: _selected,
                onSelect: _selectLog,
              ),
              if (widget.loadFailures.isNotEmpty)
                LoadFailureBanner(failures: widget.loadFailures),
              if (log.warnings.isNotEmpty) WarningBanner(notes: log.warnings),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 900;
                    if (!wide) {
                      return Column(
                        children: [
                          SummaryStrip(controller: _controller),
                          Expanded(child: _ChartPanel(controller: _controller)),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        SizedBox(
                          width: 326,
                          child: MissionSidebar(controller: _controller),
                        ),
                        const VerticalDivider(width: 1, thickness: 1),
                        Expanded(child: _ChartPanel(controller: _controller)),
                      ],
                    );
                  },
                ),
              ),
              PlaybackBar(controller: _controller),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.logs,
    required this.selected,
    required this.onSelect,
  });

  final List<FlightLog> logs;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 700;
        return Container(
          padding: EdgeInsets.fromLTRB(
            compact ? 14 : 20,
            compact ? 10 : 14,
            compact ? 14 : 20,
            compact ? 10 : 14,
          ),
          decoration: const BoxDecoration(
            color: AppColors.panel,
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'FLIGHT LOG EXPLORER',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 12 : 14.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: compact ? 1.4 : 2.2,
                        color: AppColors.text,
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 3),
                      Text(
                        'GROUND STATION · TELEMETRY PLAYBACK',
                        style: labelText(size: 8.5, color: AppColors.dim),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _StatusChip(compact: compact),
              SizedBox(width: compact ? 8 : 14),
              _LogSelector(
                logs: logs,
                selected: selected,
                onSelect: onSelect,
                compact: compact,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.battery.withValues(alpha: 0.08),
        border: Border.all(color: AppColors.battery.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: const BoxDecoration(
              color: AppColors.battery,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            compact ? 'SIM' : 'OFFLINE · SIMULATED',
            style: monoText(
              size: compact ? 8.5 : 9,
              color: AppColors.battery,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}

class _LogSelector extends StatelessWidget {
  const _LogSelector({
    required this.logs,
    required this.selected,
    required this.onSelect,
    required this.compact,
  });

  final List<FlightLog> logs;
  final int selected;
  final ValueChanged<int> onSelect;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.panelRaised,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          key: const Key('log-selector'),
          value: selected,
          isDense: true,
          focusColor: Colors.transparent,
          dropdownColor: AppColors.panelRaised,
          borderRadius: BorderRadius.circular(4),
          style: monoText(size: 11.5, color: AppColors.text),
          icon: const Icon(
            Icons.expand_more_rounded,
            size: 16,
            color: AppColors.muted,
          ),
          items: [
            for (var i = 0; i < logs.length; i++)
              DropdownMenuItem<int>(
                value: i,
                child: SizedBox(
                  width: compact ? 116 : 168,
                  child: Text(
                    logs[i].name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: monoText(size: 11.5, color: AppColors.text),
                  ),
                ),
              ),
          ],
          onChanged: (value) {
            if (value != null) onSelect(value);
          },
        ),
      ),
    );
  }
}

class _ChartPanel extends StatelessWidget {
  const _ChartPanel({required this.controller});

  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    final log = controller.log;
    final sample = controller.currentSample;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 700;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 12 : 18,
            12,
            compact ? 12 : 18,
            10,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    'TELEMETRY',
                    style: labelText(
                      size: 10,
                      color: AppColors.text,
                    ).copyWith(letterSpacing: 2),
                  ),
                  const SizedBox(width: 14),
                  if (!compact) ...[
                    const _LegendDot(
                      color: AppColors.altitude,
                      label: 'ALT (m)',
                    ),
                    const SizedBox(width: 10),
                    const _LegendDot(
                      color: AppColors.speed,
                      label: 'SPD (m/s)',
                    ),
                    const SizedBox(width: 10),
                    const _LegendDot(
                      color: AppColors.battery,
                      label: 'BATT (%)',
                    ),
                  ],
                  const Spacer(),
                  if (compact)
                    InkWell(
                      key: const Key('open-events'),
                      onTap: () => _showEvents(context, controller),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          'EVENTS (${log.events.length})',
                          style: monoText(size: 9, color: AppColors.muted),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: TelemetryChart(
                  log: log,
                  position: controller.position,
                  onSeek: controller.seek,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _Readout(
                    label: 'ALTITUDE',
                    value: sample.altitudeM.toStringAsFixed(1),
                    unit: 'm',
                    color: AppColors.altitude,
                  ),
                  _Readout(
                    label: 'GROUND SPEED',
                    value: sample.speedMs.toStringAsFixed(1),
                    unit: 'm/s',
                    color: AppColors.speed,
                  ),
                  _Readout(
                    label: 'BATTERY',
                    value: sample.batteryPct.toStringAsFixed(0),
                    unit: '%',
                    color: AppColors.battery,
                  ),
                  if (!compact)
                    _Readout(
                      label: 'ELAPSED',
                      value: formatClock(controller.position),
                      unit: '',
                      color: AppColors.muted,
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

void _showEvents(BuildContext context, PlaybackController controller) {
  final log = controller.log;
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
    ),
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'EVENT MARKERS',
              style: labelText(size: 9.5, color: AppColors.text),
            ),
            const SizedBox(height: 10),
            if (log.events.isEmpty)
              Text(
                'No event markers in this log.',
                style: monoText(size: 10.5, color: AppColors.dim),
              )
            else
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (var i = 0; i < log.events.length; i++)
                        EventTile(
                          key: ValueKey('sheet-event-$i'),
                          event: log.events[i],
                          index: i,
                          onTap: () {
                            controller.seek(log.events[i].time);
                            Navigator.of(context).pop();
                          },
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: monoText(size: 9, color: AppColors.muted)),
      ],
    );
  }
}

class _Readout extends StatelessWidget {
  const _Readout({
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
  });

  final String label;
  final String value;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: labelText(size: 8, color: AppColors.dim)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(value, style: monoText(size: 17, color: color)),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 3),
                  Text(unit, style: monoText(size: 9.5, color: AppColors.dim)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
