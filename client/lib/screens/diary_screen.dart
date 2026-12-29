// AI-assisted (Claude), TUR-19. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../diary/diary_api.dart';
import '../working_hours/working_hours_api.dart';
import 'load_page.dart';
import 'page_parts.dart';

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
          Text('יום ${dayText(diary.day)}', style: texts.titleLarge),
          const SizedBox(height: 4),
          Text(_countText(diary.appointments.length)),
          const SizedBox(height: 16),
          for (final (index, appointment) in diary.appointments.indexed)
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
    },
  );
}

String _countText(int count) => switch (count) {
  0 => 'אין תורים היום.',
  1 => 'תור אחד',
  _ => '$count תורים',
};
