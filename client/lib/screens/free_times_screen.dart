// AI-assisted (Claude), TUR-16, TUR-17 and TUR-18. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../businesses/businesses_api.dart';
import '../services/services_api.dart';
import '../working_hours/working_hours_api.dart';
import 'booked_screen.dart';
import 'load_page.dart';

/// A customer sees here when the service is free, and books a day and a time.
class FreeTimesScreen extends StatelessWidget {
  const FreeTimesScreen(this.api, this.business, this.service, {super.key});

  final BusinessesApi api;
  final Business business;
  final Service service;

  @override
  Widget build(BuildContext context) => LoadPage(
    title: business.name,
    load: () => api.loadFreeTimes(business, service),
    builder: (context, days) => _FreeTimes(api, business, service, days),
  );
}

class _FreeTimes extends StatefulWidget {
  const _FreeTimes(this.api, this.business, this.service, this.days);

  final BusinessesApi api;
  final Business business;
  final Service service;
  final List<FreeDay> days;

  @override
  State<_FreeTimes> createState() => _FreeTimesState();
}

class _FreeTimesState extends State<_FreeTimes> {
  late List<FreeDay> _days = widget.days;

  /// Starts from the first day that has a free time. Null when there is none.
  late FreeDay? _day = _firstFreeDay();
  String? _time;
  bool _busy = false;
  String? _error;

  /// Explains why the free times on the screen changed. Stays until the next try.
  String? _notice;
  final _scroll = ScrollController();

  FreeDay? _firstFreeDay() =>
      _days.where((day) => day.times.isNotEmpty).firstOrNull;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _book(DateTime day, String time) async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.api.book(widget.business, widget.service, day, time);
      if (!mounted) return;
      // Replaces this screen, so going back does not return to the old free times.
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => BookedScreen(
            business: widget.business,
            service: widget.service,
            when: _whenText(day, time),
          ),
        ),
      );
    } on TimeTakenError {
      await _refresh(day, time);
    } on AppError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Someone else got [time] on [day]. Shows what is free now, on the same day
  /// if possible.
  Future<void> _refresh(DateTime day, String time) async {
    final taken =
        'השעה $time ביום ${_dayText(day)} כבר לא פנויה, והתור לא נקבע.';
    try {
      final days = await widget.api.loadFreeTimes(
        widget.business,
        widget.service,
      );
      if (!mounted) return;
      setState(() {
        _days = days;
        _day =
            days
                .where((free) => free.day == day && free.times.isNotEmpty)
                .firstOrNull ??
            _firstFreeDay();
        _time = null;
        _notice = _day == null
            ? taken
            : '$taken הרשימה עודכנה ואפשר לבחור שעה אחרת.';
      });
      // The message is at the top, and the button was at the bottom.
      _scroll.jumpTo(0);
    } on AppError catch (error) {
      if (mounted) setState(() => _error = '$taken ${error.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final titles = Theme.of(context).textTheme.titleMedium;
    final chosen = _day;
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${widget.service.name}, ${durationText(widget.service.minutes)}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        if (_notice case final notice?) ...[
          _Notice(notice),
          const SizedBox(height: 16),
        ],
        if (chosen == null)
          const Text('אין שעות פנויות בשבועיים הקרובים.')
        else ...[
          Text('באיזה יום?', style: titles),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final day in _days)
                ChoiceChip(
                  label: Text(_dayText(day.day)),
                  selected: day == chosen,
                  // A day without free times is shown, but cannot be chosen.
                  onSelected: day.times.isEmpty
                      ? null
                      : (_) => setState(() {
                          _day = day;
                          _time = null;
                          _error = null;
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
              for (final time in chosen.times)
                ChoiceChip(
                  label: Text(time),
                  selected: time == _time,
                  onSelected: (_) => setState(() {
                    _time = time;
                    _error = null;
                  }),
                ),
            ],
          ),
          if (_time case final time?) ...[
            const SizedBox(height: 24),
            Semantics(
              liveRegion: true,
              child: Text(
                'בחרת: ${_whenText(chosen.day, time)}.',
                style: titles,
              ),
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
              const SizedBox(height: 16),
            ],
            FilledButton(
              onPressed: _busy ? null : () => _book(chosen.day, time),
              child: Text(_busy ? 'רק רגע…' : 'קביעת התור'),
            ),
          ],
        ],
      ],
    );
  }
}

/// A message that stands out, and that a screen reader says by itself.
class _Notice extends StatelessWidget {
  const _Notice(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Card.filled(
        margin: EdgeInsets.zero,
        color: colors.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            message,
            style: TextStyle(color: colors.onErrorContainer),
          ),
        ),
      ),
    );
  }
}

/// A time such as יום שלישי 29.12 בשעה 09:00.
String _whenText(DateTime day, String time) =>
    'יום ${_dayText(day)} בשעה $time';

/// A day such as שלישי 29.12.
String _dayText(DateTime day) {
  final (_, name) = weekDays.firstWhere((weekDay) => weekDay.$1 == day.weekday);
  return '$name ${day.day}.${day.month}';
}
