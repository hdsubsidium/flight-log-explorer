import 'package:material_ui/material_ui.dart';

import '../../playback/playback_controller.dart';
import '../../util/duration_format.dart';
import '../theme.dart';

String formatSpeed(double speed) {
  final rounded = speed.roundToDouble();
  final text = speed == rounded ? rounded.toStringAsFixed(0) : speed.toString();
  return '${text}x';
}

/// Transport controls: play/pause, event stepping, scrub slider, clock and speed.
class PlaybackBar extends StatelessWidget {
  const PlaybackBar({super.key, required this.controller});

  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.panel,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;
          return Row(
            children: [
              if (!compact) ...[
                _TransportButton(
                  icon: Icons.skip_previous_rounded,
                  tooltip: 'Previous event',
                  buttonKey: const Key('prev-event'),
                  onPressed: controller.jumpToPreviousEvent,
                ),
                const SizedBox(width: 6),
              ],
              _PlayButton(controller: controller),
              if (!compact) ...[
                const SizedBox(width: 6),
                _TransportButton(
                  icon: Icons.skip_next_rounded,
                  tooltip: 'Next event',
                  buttonKey: const Key('next-event'),
                  onPressed: controller.jumpToNextEvent,
                ),
                const SizedBox(width: 16),
              ] else
                const SizedBox(width: 10),
              Expanded(
                child: Slider(
                  key: const Key('timeline-slider'),
                  value: controller.progress,
                  onChangeStart: (_) => controller.pause(),
                  onChanged: controller.seekToProgress,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${formatClock(controller.position)}'
                ' / ${formatClock(controller.log.duration)}',
                key: const Key('clock-readout'),
                style: monoText(
                  size: compact ? 10.5 : 12.5,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(width: 12),
              if (compact)
                _SpeedMenu(controller: controller)
              else
                _SpeedChips(controller: controller),
            ],
          );
        },
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.controller});

  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    final playing = controller.isPlaying;
    return IconButton(
      key: const Key('playback-toggle'),
      onPressed: controller.toggle,
      tooltip: playing ? 'Pause' : 'Play',
      style: IconButton.styleFrom(
        backgroundColor: AppColors.altitude,
        foregroundColor: AppColors.background,
        shape: const CircleBorder(),
        minimumSize: const Size(42, 42),
        padding: EdgeInsets.zero,
      ),
      icon: Icon(
        playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
        size: 23,
      ),
    );
  }
}

class _TransportButton extends StatelessWidget {
  const _TransportButton({
    required this.icon,
    required this.tooltip,
    required this.buttonKey,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final Key buttonKey;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: buttonKey,
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
      style: IconButton.styleFrom(
        foregroundColor: AppColors.muted,
        minimumSize: const Size(34, 34),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class _SpeedChips extends StatelessWidget {
  const _SpeedChips({required this.controller});

  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final speed in PlaybackController.speeds)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: _SpeedChip(
              speed: speed,
              selected: controller.speed == speed,
              onTap: () => controller.setSpeed(speed),
            ),
          ),
      ],
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({
    required this.speed,
    required this.selected,
    required this.onTap,
  });

  final double speed;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.altitude.withValues(alpha: 0.14) : null,
          border: Border.all(
            color: selected ? AppColors.altitude : AppColors.border,
          ),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(
          formatSpeed(speed),
          style: monoText(
            size: 10,
            color: selected ? AppColors.altitude : AppColors.muted,
          ),
        ),
      ),
    );
  }
}

class _SpeedMenu extends StatelessWidget {
  const _SpeedMenu({required this.controller});

  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<double>(
      key: const Key('speed-menu'),
      tooltip: 'Playback speed',
      initialValue: controller.speed,
      onSelected: controller.setSpeed,
      color: AppColors.panelRaised,
      itemBuilder: (context) => [
        for (final speed in PlaybackController.speeds)
          PopupMenuItem<double>(
            value: speed,
            child: Text(formatSpeed(speed), style: monoText(size: 11)),
          ),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatSpeed(controller.speed),
            style: monoText(size: 10.5, color: AppColors.altitude),
          ),
          const Icon(Icons.expand_more, size: 16),
        ],
      ),
    );
  }
}
