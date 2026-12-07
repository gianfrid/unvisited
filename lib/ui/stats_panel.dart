/// The recording dashboard's expanded stats panel: the engine's live
/// numbers as a compact two-column grid in the card that replaces the
/// HUD chip while expanded. The whole card is the collapse tap target,
/// with the chevron at the grid's right end marking it.
library;

import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../recording/recording_session.dart';
import 'format.dart';

class StatsPanel extends StatelessWidget {
  const StatsPanel({
    super.key,
    required this.session,
    required this.strings,
    required this.onTap,
  });

  final RecordingSession session;
  final AppStrings strings;

  /// Tapping the panel collapses it back to the small HUD chip.
  final void Function() onTap;

  @override
  Widget build(BuildContext context) {
    String kmh(double? metersPerSecond) => metersPerSecond == null
        ? '—'
        : '${(metersPerSecond * 3.6).toStringAsFixed(1)} km/h';
    final moving = session.movingTime;
    final avg = moving.inSeconds > 0
        ? session.distanceMeters / moving.inSeconds
        : null;
    final rows = <(String, String)>[
      // The live speed is the chip's headline readout, not a panel row.
      (strings.statAvgSpeed, kmh(avg)),
      (strings.statMaxSpeed, kmh(session.peakSpeed)),
      (
        strings.statDistance,
        session.distanceMeters > 0
            ? formatDistance(session.distanceMeters)
            : '—',
      ),
      (strings.statElapsed, formatDuration(session.elapsed)),
      (strings.statMoving, formatDuration(moving)),
      if (session.currentEle != null)
        (strings.statAltitude, '${session.currentEle!.round()} m'),
    ];
    // Two per row: six stats fill three rows, keeping the card (and the
    // bottom column the follow-camera must clear) short.
    final grid = <TableRow>[
      for (var i = 0; i < rows.length; i += 2)
        TableRow(
          children: [
            _cell(context, rows[i]),
            if (i + 1 < rows.length)
              _cell(context, rows[i + 1])
            else
              const SizedBox.shrink(),
          ],
        ),
    ];
    return Card(
      child: InkWell(
        key: const ValueKey('stats-panel'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Table(
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  columnWidths: const {
                    0: FlexColumnWidth(),
                    1: FlexColumnWidth(),
                  },
                  children: grid,
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.expand_less,
                size: 18,
                color: Theme.of(context).hintColor,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One stat: the label above its value, in a fixed half-width cell.
  Widget _cell(BuildContext context, (String, String) stat) {
    final (label, value) = stat;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
