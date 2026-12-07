import 'package:material_ui/material_ui.dart';

import '../../domain/flight_event.dart';
import '../../playback/playback_controller.dart';
import '../../util/duration_format.dart';
import '../theme.dart';

/// Left-hand mission panel: provenance, summary metrics, event index and any
/// parser notes for the loaded recording.
class MissionSidebar extends StatelessWidget {
  const MissionSidebar({super.key, required this.controller});

  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    final log = controller.log;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionLabel('MISSION'),
          const SizedBox(height: 8),
          Text(
            log.name,
            style: const TextStyle(
              color: AppColors.text,
              fontSize: 19,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            log.source,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: monoText(size: 9.5, color: AppColors.dim),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _MetaCell(
                  label: 'DURATION',
                  value: formatClock(log.duration),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetaCell(
                  label: 'FRAMES',
                  value: '${log.samples.length}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const _SectionLabel('SUMMARY'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetricCell(
                label: 'MAX ALT',
                value: '${log.altitude.max.toStringAsFixed(1)} m',
                color: AppColors.altitude,
              ),
              _MetricCell(
                label: 'MAX SPD',
                value: '${log.speed.max.toStringAsFixed(1)} m/s',
                color: AppColors.speed,
              ),
              _MetricCell(
                label: 'MIN BATT',
                value: '${log.battery.min.toStringAsFixed(0)} %',
                color: AppColors.battery,
              ),
              _MetricCell(
                label: 'DRAIN',
                value: '${log.batteryDrainPerMinute.toStringAsFixed(1)} %/min',
                color: AppColors.muted,
              ),
            ],
          ),
          const SizedBox(height: 22),
          _SectionLabel('EVENTS (${log.events.length})'),
          const SizedBox(height: 8),
          if (log.events.isEmpty)
            Text(
              'No event markers in this log.',
              style: monoText(size: 10.5, color: AppColors.dim),
            )
          else
            for (var i = 0; i < log.events.length; i++)
              EventTile(
                key: ValueKey('event-$i'),
                event: log.events[i],
                index: i,
                onTap: () => controller.seek(log.events[i].time),
              ),
          if (log.warnings.isNotEmpty) ...[
            const SizedBox(height: 22),
            const _SectionLabel('PARSER NOTES', color: AppColors.warning),
            const SizedBox(height: 8),
            for (final warning in log.warnings)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  warning,
                  style: monoText(
                    size: 9.5,
                    color: AppColors.muted,
                    weight: FontWeight.w400,
                  ).copyWith(height: 1.45),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class EventTile extends StatelessWidget {
  const EventTile({
    super.key,
    required this.event,
    required this.index,
    required this.onTap,
  });

  final FlightEvent event;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = switch (event.severity) {
      EventSeverity.info => AppColors.info,
      EventSeverity.warning => AppColors.warning,
      EventSeverity.critical => AppColors.critical,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          hoverColor: AppColors.panelRaised,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 54,
                  child: Text(
                    formatClock(event.time),
                    style: monoText(size: 10, color: AppColors.muted),
                  ),
                ),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    event.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.text, fontSize: 12),
                  ),
                ),
                Text(
                  event.severity.label,
                  style: monoText(size: 8, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact metric strip used when the sidebar does not fit.
class SummaryStrip extends StatelessWidget {
  const SummaryStrip({super.key, required this.controller});

  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    final log = controller.log;
    return SizedBox(
      key: const Key('summary-strip'),
      height: 64,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        children: [
          _StripCell(
            label: 'MAX ALT',
            value: '${log.altitude.max.toStringAsFixed(0)} m',
          ),
          _StripCell(
            label: 'MAX SPD',
            value: '${log.speed.max.toStringAsFixed(1)} m/s',
          ),
          _StripCell(
            label: 'MIN BATT',
            value: '${log.battery.min.toStringAsFixed(0)} %',
          ),
          _StripCell(label: 'EVENTS', value: '${log.events.length}'),
          _StripCell(label: 'FRAMES', value: '${log.samples.length}'),
        ],
      ),
    );
  }
}

class _StripCell extends StatelessWidget {
  const _StripCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.panel,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: labelText(size: 8.5)),
          const SizedBox(height: 2),
          Text(value, style: monoText(size: 11.5)),
        ],
      ),
    );
  }
}

class _MetaCell extends StatelessWidget {
  const _MetaCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: labelText(size: 8.5)),
        const SizedBox(height: 3),
        Text(value, style: monoText(size: 12)),
      ],
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 143,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.panel,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: labelText(size: 8.5)),
          const SizedBox(height: 4),
          Text(value, style: monoText(size: 14, color: color)),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.color = AppColors.muted});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: labelText(color: color, size: 9));
}
