// AI-assisted (Claude), TUR-14. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../working_hours/working_hours_api.dart';

/// The days as an Israeli week shows them. The numbers are [DateTime.weekday].
const _days = [
  (DateTime.sunday, 'ראשון'),
  (DateTime.monday, 'שני'),
  (DateTime.tuesday, 'שלישי'),
  (DateTime.wednesday, 'רביעי'),
  (DateTime.thursday, 'חמישי'),
  (DateTime.friday, 'שישי'),
  (DateTime.saturday, 'שבת'),
];

/// Every quarter of an hour in a day: 00:00, 00:15 and so on until 23:45.
final _times = [
  for (var minutes = 0; minutes < 24 * 60; minutes += 15) _format(minutes),
];

String _format(int minutes) =>
    '${'${minutes ~/ 60}'.padLeft(2, '0')}:'
    '${'${minutes % 60}'.padLeft(2, '0')}';

/// An owner sets here when the business is open in a regular week.
class WorkingHoursScreen extends StatefulWidget {
  const WorkingHoursScreen(this.api, {super.key});

  final WorkingHoursApi api;

  @override
  State<WorkingHoursScreen> createState() => _WorkingHoursScreenState();
}

class _WorkingHoursScreenState extends State<WorkingHoursScreen> {
  /// Null until the server answers.
  Week? _week;
  bool _saving = false;
  bool _saved = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final week = await widget.api.load();
      if (mounted) setState(() => _week = week);
    } on AppError catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _saved = false;
      _error = null;
    });
    try {
      final saved = await widget.api.save(_week!);
      if (!mounted) return;
      setState(() {
        _week = saved;
        _saved = true;
      });
    } on AppError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _setDay(int weekday, List<OpenHours> ranges) => setState(() {
    _saved = false;
    if (ranges.isEmpty) {
      _week!.remove(weekday);
    } else {
      _week![weekday] = ranges;
    }
  });

  @override
  Widget build(BuildContext context) {
    final week = _week;
    return Scaffold(
      appBar: AppBar(title: const Text('שעות עבודה')),
      body: Center(
        child: week == null
            ? _loadingOrError()
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  children: [
                    Expanded(child: _dayList(week)),
                    _saveBar(week),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _loadingOrError() => _error == null
      ? const CircularProgressIndicator()
      : Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Text(_error!),
            FilledButton(onPressed: _load, child: const Text('לנסות שוב')),
          ],
        );

  // While saving, the days are locked, so that the answer of the server does
  // not erase a change that was made in the meantime.
  Widget _dayList(Week week) => AbsorbPointer(
    absorbing: _saving,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('באילו ימים ושעות העסק פתוח בשבוע רגיל?'),
        const SizedBox(height: 8),
        for (final (weekday, name) in _days)
          _DayCard(
            key: ValueKey(weekday),
            name: name,
            ranges: week[weekday] ?? const [],
            onChanged: (ranges) => _setDay(weekday, ranges),
          ),
      ],
    ),
  );

  Widget _saveBar(Week week) {
    final hasMistake = week.values.any((ranges) => dayError(ranges) != null);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (_error != null) _ErrorText(_error!),
          if (_saved)
            Semantics(
              liveRegion: true,
              child: const Text('שעות העבודה נשמרו.'),
            ),
          FilledButton(
            onPressed: _saving || hasMistake ? null : _save,
            child: Text(_saving ? 'רק רגע…' : 'שמירה'),
          ),
        ],
      ),
    );
  }
}

/// One day: a switch for open or closed, and the hours if it is open.
class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.name,
    required this.ranges,
    required this.onChanged,
    super.key,
  });

  final String name;
  final List<OpenHours> ranges;
  final ValueChanged<List<OpenHours>> onChanged;

  void _replace(int index, OpenHours range) =>
      onChanged([...ranges]..[index] = range);

  /// Starts an hour after the last range, which leaves a break between them.
  void _addRange() {
    final last = _times.indexOf(ranges.last.closes);
    String after(int quarters) =>
        _times[(last + quarters).clamp(0, _times.length - 1)];
    onChanged([...ranges, (opens: after(4), closes: after(12))]);
  }

  @override
  Widget build(BuildContext context) {
    final error = dayError(ranges);
    return Card(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              title: Text('יום $name'),
              subtitle: ranges.isEmpty ? const Text('סגור') : null,
              value: ranges.isNotEmpty,
              onChanged: (open) =>
                  onChanged([if (open) (opens: '09:00', closes: '17:00')]),
            ),
            for (final (index, range) in ranges.indexed)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: _TimeField(
                        label: 'פתיחה',
                        value: range.opens,
                        onChanged: (time) => _replace(index, (
                          opens: time,
                          closes: range.closes,
                        )),
                      ),
                    ),
                    Expanded(
                      child: _TimeField(
                        label: 'סגירה',
                        value: range.closes,
                        onChanged: (time) =>
                            _replace(index, (opens: range.opens, closes: time)),
                      ),
                    ),
                    if (ranges.length > 1)
                      IconButton(
                        tooltip: 'מחיקת השעות האלה',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () =>
                            onChanged([...ranges]..removeAt(index)),
                      ),
                  ],
                ),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _ErrorText(error),
              ),
            if (ranges.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: TextButton.icon(
                  onPressed: _addRange,
                  icon: const Icon(Icons.add),
                  label: const Text('עוד שעות באותו יום, אחרי הפסקה'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(labelText: label, isDense: true),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          isDense: true,
          menuMaxHeight: 320,
          items: [
            for (final time in _times)
              DropdownMenuItem(value: time, child: Text(time)),
          ],
          onChanged: (time) => onChanged(time!),
        ),
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}
