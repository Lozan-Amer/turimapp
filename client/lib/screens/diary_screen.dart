// AI-assisted (Claude), TUR-19 and TUR-36. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../diary/diary_api.dart';
import '../working_hours/working_hours_api.dart';
import 'day_row.dart';
import 'load_page.dart';
import 'page_parts.dart';

/// An owner sees here the appointments of today, and of any day after it that
/// customers can already book.
class DiaryScreen extends StatelessWidget {
  const DiaryScreen(this.api, {super.key});

  final DiaryApi api;

  @override
  Widget build(BuildContext context) => LoadPage(
    title: 'יומן התורים',
    load: api.loadDays,
    builder: (context, days) => _Days(days),
  );
}

class _Days extends StatefulWidget {
  const _Days(this.days);

  final List<Diary> days;

  @override
  State<_Days> createState() => _DaysState();
}

class _DaysState extends State<_Days> {
  /// Today is always the first day.
  late Diary _chosen = widget.days.first;

  @override
  Widget build(BuildContext context) {
    final appointments = _chosen.appointments;
    final when = switch (widget.days.indexOf(_chosen)) {
      0 => 'היום, ',
      1 => 'מחר, ',
      _ => '',
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DayRow(
          days: [
            for (final (:day, :appointments) in widget.days)
              (
                day: day,
                enabled: true,
                note: appointments.isEmpty
                    ? 'אין'
                    : _countText(appointments.length),
              ),
          ],
          chosen: _chosen.day,
          onChosen: (day) => setState(
            () => _chosen = widget.days.firstWhere((diary) => diary.day == day),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          '$whenיום ${dayText(_chosen.day)}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          appointments.isEmpty
              ? 'אין תורים ביום הזה.'
              : _countText(appointments.length),
        ),
        const SizedBox(height: 16),
        for (final (index, appointment) in appointments.indexed)
          TimeCard(
            highlighted: index.isOdd,
            time: BigTime(appointment.starts),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(appointment.customer, style: cardTitle),
                Text('${appointment.service}, עד ${appointment.ends}'),
              ],
            ),
          ),
      ],
    );
  }
}

String _countText(int count) => count == 1 ? 'תור אחד' : '$count תורים';
