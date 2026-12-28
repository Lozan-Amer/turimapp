// AI-assisted (Claude), TUR-16. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../businesses/businesses_api.dart';
import '../services/services_api.dart';
import '../working_hours/working_hours_api.dart';
import 'load_page.dart';

/// A customer sees here when the service is free, and chooses a day and a time.
class FreeTimesScreen extends StatelessWidget {
  const FreeTimesScreen(this.api, this.business, this.service, {super.key});

  final BusinessesApi api;
  final Business business;
  final Service service;

  @override
  Widget build(BuildContext context) => LoadPage(
    title: business.name,
    load: () => api.loadFreeTimes(business, service),
    builder: (context, days) => days.every((day) => day.times.isEmpty)
        ? const Center(child: Text('אין שעות פנויות בשבועיים הקרובים.'))
        : _FreeTimes(service, days),
  );
}

class _FreeTimes extends StatefulWidget {
  const _FreeTimes(this.service, this.days);

  final Service service;
  final List<FreeDay> days;

  @override
  State<_FreeTimes> createState() => _FreeTimesState();
}

class _FreeTimesState extends State<_FreeTimes> {
  /// Starts from the first day that has a free time.
  late FreeDay _day = widget.days.firstWhere((day) => day.times.isNotEmpty);
  String? _time;

  @override
  Widget build(BuildContext context) {
    final titles = Theme.of(context).textTheme.titleMedium;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${widget.service.name}, ${durationText(widget.service.minutes)}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        Text('באיזה יום?', style: titles),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final day in widget.days)
              ChoiceChip(
                label: Text(_dayText(day.day)),
                selected: day == _day,
                // A day without free times is shown, but cannot be chosen.
                onSelected: day.times.isEmpty
                    ? null
                    : (_) => setState(() {
                        _day = day;
                        _time = null;
                      }),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Text('באיזו שעה?', style: titles),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final time in _day.times)
              ChoiceChip(
                label: Text(time),
                selected: time == _time,
                onSelected: (_) => setState(() => _time = time),
              ),
          ],
        ),
        if (_time != null) ...[
          const SizedBox(height: 24),
          Semantics(
            liveRegion: true,
            child: Text(
              'בחרת: יום ${_dayText(_day.day)} בשעה $_time.',
              style: titles,
            ),
          ),
          // The booking story replaces this line with a button.
          const Text('התור עוד לא נקבע. קביעת תור תתווסף בהמשך.'),
        ],
      ],
    );
  }
}

/// A day such as שלישי 29.12.
String _dayText(DateTime day) {
  final (_, name) = weekDays.firstWhere((weekDay) => weekDay.$1 == day.weekday);
  return '$name ${day.day}.${day.month}';
}
