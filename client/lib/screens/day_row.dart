// AI-assisted (Claude), TUR-16 and TUR-36. Needs human review.
import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';

import '../working_hours/working_hours_api.dart';

/// One day in a [DayRow]. A [note] is a short text below the date.
typedef DayChoice = ({DateTime day, bool enabled, String? note});

/// A row of days to choose from, that also moves sideways.
class DayRow extends StatefulWidget {
  const DayRow({
    required this.days,
    required this.chosen,
    required this.onChosen,
    super.key,
  });

  final List<DayChoice> days;
  final DateTime chosen;
  final ValueChanged<DateTime> onChosen;

  @override
  State<DayRow> createState() => _DayRowState();
}

class _DayRowState extends State<DayRow> {
  /// The day that is chosen now, so that the row can move to it.
  final _chosenDay = GlobalKey();

  @override
  void initState() {
    super.initState();
    _showChosenDay();
  }

  @override
  void didUpdateWidget(DayRow old) {
    super.didUpdateWidget(old);
    if (widget.chosen != old.chosen) _showChosenDay();
  }

  /// The chosen day may be far in the row, outside the screen.
  void _showChosenDay() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final day = _chosenDay.currentContext;
    if (day == null) return;
    Scrollable.of(day).position
        .ensureVisible(day.findRenderObject()!, alignment: 0.5);
  });

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    // On a computer too, the row moves when it is dragged.
    behavior: ScrollConfiguration.of(context)
        .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        spacing: 8,
        children: [
          for (final choice in widget.days)
            ChoiceChip(
              key: choice.day == widget.chosen ? _chosenDay : null,
              label: _DayLabel(choice.day, choice.note),
              padding: const EdgeInsets.symmetric(vertical: 8),
              selected: choice.day == widget.chosen,
              onSelected: choice.enabled
                  ? (_) => widget.onChosen(choice.day)
                  : null,
            ),
        ],
      ),
    ),
  );
}

/// The name of the day, its date below, and then the note.
class _DayLabel extends StatelessWidget {
  const _DayLabel(this.day, this.note);

  final DateTime day;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final [weekday, date] = dayText(day).split(' ');
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$weekday\n', style: const TextStyle(fontSize: 14)),
          TextSpan(
            text: date,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          if (note != null)
            TextSpan(text: '\n$note', style: const TextStyle(fontSize: 14)),
        ],
      ),
      semanticsLabel: [dayText(day), ?note].join(', '),
      // A chip shows only one line, unless it is told otherwise.
      maxLines: note == null ? 2 : 3,
      textAlign: TextAlign.center,
    );
  }
}
