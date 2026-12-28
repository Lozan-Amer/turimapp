// AI-assisted (Claude), TUR-19. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../diary/diary_api.dart';
import '../working_hours/working_hours_api.dart';
import 'load_page.dart';

/// An owner sees here all the appointments of today.
class DiaryScreen extends StatelessWidget {
  const DiaryScreen(this.api, {super.key});

  final DiaryApi api;

  @override
  Widget build(BuildContext context) => LoadPage(
    title: 'התורים של היום',
    load: api.loadToday,
    builder: (context, diary) {
      final texts = Theme.of(context).textTheme;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(_dayText(diary.day), style: texts.titleLarge),
          const SizedBox(height: 4),
          Text(_countText(diary.appointments.length)),
          const SizedBox(height: 16),
          for (final appointment in diary.appointments)
            Card(
              child: ListTile(
                leading: Text(appointment.starts, style: texts.titleLarge),
                title: Text(appointment.customer),
                subtitle: Text(
                  '${appointment.service}, עד ${appointment.ends}',
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// A day such as יום שלישי 29.12.
String _dayText(DateTime day) {
  final (_, name) = weekDays.firstWhere((weekDay) => weekDay.$1 == day.weekday);
  return 'יום $name ${day.day}.${day.month}';
}

String _countText(int count) => switch (count) {
  0 => 'אין תורים היום.',
  1 => 'תור אחד',
  _ => '$count תורים',
};
