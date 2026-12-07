import 'package:material_ui/material_ui.dart';

import '../../data/bundled_flight_logs.dart';
import '../theme.dart';

/// Warns that the loaded CSV had rows the parser had to repair or drop.
class WarningBanner extends StatelessWidget {
  const WarningBanner({super.key, required this.notes});

  final List<String> notes;

  @override
  Widget build(BuildContext context) {
    final count = notes.length;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showNotes(context, notes),
        child: Container(
          key: const Key('warning-banner'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.warning.withValues(alpha: 0.08),
            border: Border(
              left: const BorderSide(color: AppColors.warning, width: 3),
              bottom: BorderSide(
                color: AppColors.warning.withValues(alpha: 0.25),
              ),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.report_gmailerrorred_rounded,
                size: 16,
                color: AppColors.warning,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'MALFORMED INPUT · $count parser note${count == 1 ? '' : 's'} — '
                  'some lines were repaired or dropped. Tap for details.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: monoText(size: 10.5, color: AppColors.warning),
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: AppColors.warning,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _showNotes(BuildContext context, List<String> notes) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.panelRaised,
      title: Text('Parser notes', style: monoText(size: 14)),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final note in notes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    note,
                    style: monoText(
                      size: 10.5,
                      color: AppColors.muted,
                      weight: FontWeight.w400,
                    ).copyWith(height: 1.45),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('CLOSE'),
        ),
      ],
    ),
  );
}

/// Shown when a bundled file could not be read or parsed at all.
class LoadFailureBanner extends StatelessWidget {
  const LoadFailureBanner({super.key, required this.failures});

  final List<LogLoadFailure> failures;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.critical.withValues(alpha: 0.10),
        border: const Border(
          left: BorderSide(color: AppColors.critical, width: 3),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: AppColors.critical,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${failures.length} sample log${failures.length == 1 ? '' : 's'} '
              'could not be loaded: ${failures.first.message}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: monoText(size: 10.5, color: AppColors.critical),
            ),
          ),
        ],
      ),
    );
  }
}
