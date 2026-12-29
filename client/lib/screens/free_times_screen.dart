// AI-assisted (Claude), TUR-16, TUR-17, TUR-18 and TUR-20. Needs human review.
import 'dart:ui' show PointerDeviceKind;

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
    builder: (context, days) => ChooseTime(
      days: days,
      reload: () => api.loadFreeTimes(business, service),
      header: Text(
        '${service.name}, ${durationText(service.minutes)}',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      actionLabel: 'קביעת התור',
      notDone: 'והתור לא נקבע',
      action: (day, time) => api.book(business, service, day, time),
      // Replaces this screen, so going back does not return to the old free times.
      onDone: (day, time) => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => BookedScreen(
            business: business,
            service: service,
            when: whenText(day, time),
          ),
        ),
      ),
    ),
  );
}

/// Lets a customer choose one of the free times, for a new appointment or for
/// one that moves (TUR-20).
class ChooseTime extends StatefulWidget {
  const ChooseTime({
    required this.days,
    required this.reload,
    required this.header,
    required this.actionLabel,
    required this.notDone,
    required this.action,
    required this.onDone,
    super.key,
  });

  final List<FreeDay> days;

  /// Loads the free times again, after the chosen one was taken.
  final Future<List<FreeDay>> Function() reload;
  final Widget header;
  final String actionLabel;

  /// What did not happen when the chosen time was taken, such as והתור לא נקבע.
  final String notDone;

  /// Sends the choice to the server.
  final Future<void> Function(DateTime day, String time) action;
  final void Function(DateTime day, String time) onDone;

  @override
  State<ChooseTime> createState() => _ChooseTimeState();
}

class _ChooseTimeState extends State<ChooseTime> {
  late List<FreeDay> _days = widget.days;

  /// Starts from the first day that has a free time. Null when there is none.
  late FreeDay? _day = _firstFreeDay();
  String? _time;
  bool _busy = false;
  String? _error;

  /// Explains why the free times on the screen changed. Stays until the next try.
  String? _notice;
  final _scroll = ScrollController();

  /// The day that is chosen now, so that the row of days can move to it.
  final _chosenDay = GlobalKey();

  @override
  void initState() {
    super.initState();
    _showChosenDay();
  }

  /// The first free day may be far in the row, outside the screen.
  void _showChosenDay() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final day = _chosenDay.currentContext;
    if (day == null) return;
    Scrollable.of(day).position
        .ensureVisible(day.findRenderObject()!, alignment: 0.5);
  });

  FreeDay? _firstFreeDay() =>
      _days.where((day) => day.times.isNotEmpty).firstOrNull;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(DateTime day, String time) async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.action(day, time);
      if (mounted) widget.onDone(day, time);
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
        'השעה $time ביום ${dayText(day)} כבר לא פנויה, ${widget.notDone}.';
    try {
      final days = await widget.reload();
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
      _showChosenDay();
    } on AppError catch (error) {
      if (mounted) setState(() => _error = '$taken ${error.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final titles = Theme.of(context).textTheme.titleMedium;
    final chosen = _day;
    final colors = Theme.of(context).colorScheme;
    final list = ListView(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      children: [
        widget.header,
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
          ScrollConfiguration(
            // On a computer too, the row moves when it is dragged.
            behavior: ScrollConfiguration.of(context)
                .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                spacing: 8,
                children: [
                  for (final day in _days)
                    ChoiceChip(
                      key: day == chosen ? _chosenDay : null,
                      label: _DayLabel(day.day),
                      padding: const EdgeInsets.symmetric(vertical: 8),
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
            ),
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
                  label: ConstrainedBox(
                    // The same width for every time, so they stand in columns.
                    constraints: const BoxConstraints(minWidth: 46),
                    child: Text(time, textAlign: TextAlign.center),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  selected: time == _time,
                  onSelected: (_) => setState(() {
                    _time = time;
                    _error = null;
                  }),
                ),
            ],
          ),
        ],
      ],
    );
    return Column(
      children: [
        Expanded(child: list),
        // Always in sight, so nobody has to look for the button below the times.
        if ((chosen, _time) case (final day?, final time?))
          Material(
            color: colors.surface,
            shape: Border(top: BorderSide(color: colors.outlineVariant)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      'בחרת: ${whenText(day.day, time)}.',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (_error != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  FilledButton(
                    onPressed: _busy ? null : () => _send(day.day, time),
                    child: Text(_busy ? 'רק רגע…' : widget.actionLabel),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The name of the day, and its date below.
class _DayLabel extends StatelessWidget {
  const _DayLabel(this.day);

  final DateTime day;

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
        ],
      ),
      semanticsLabel: dayText(day),
      // A chip shows only one line, unless it is told otherwise.
      maxLines: 2,
      textAlign: TextAlign.center,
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
String whenText(DateTime day, String time) => 'יום ${dayText(day)} בשעה $time';
