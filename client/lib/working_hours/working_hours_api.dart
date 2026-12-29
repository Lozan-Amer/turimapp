// AI-assisted (Claude), TUR-14. Needs human review.
import 'package:http/http.dart' as http;

import '../api_client.dart';

/// The days as an Israeli week shows them. The numbers are [DateTime.weekday].
const weekDays = [
  (DateTime.sunday, 'ראשון'),
  (DateTime.monday, 'שני'),
  (DateTime.tuesday, 'שלישי'),
  (DateTime.wednesday, 'רביעי'),
  (DateTime.thursday, 'חמישי'),
  (DateTime.friday, 'שישי'),
  (DateTime.saturday, 'שבת'),
];

/// A day such as שלישי 29.12.
String dayText(DateTime day) {
  final (_, name) = weekDays.firstWhere((weekDay) => weekDay.$1 == day.weekday);
  return '$name ${day.day}.${day.month}';
}

/// One range of open hours, such as 09:00 to 13:00.
///
/// The times are text like "09:00", so comparing them as text also compares
/// them as hours.
typedef OpenHours = ({String opens, String closes});

/// The ranges of each open day. The key is [DateTime.weekday]: 1 is Monday and
/// 7 is Sunday. A closed day is missing.
typedef Week = Map<int, List<OpenHours>>;

/// Loads and saves the working hours of the signed-in owner.
class WorkingHoursApi {
  WorkingHoursApi(this._api);

  static const _path = '/me/working-hours';

  final ApiClient _api;

  Future<Week> load() async => _read(await _api.send('GET', _path));

  /// Replaces the whole week, and returns it as the server saved it.
  Future<Week> save(Week week) async => _read(
    await _api.send('PUT', _path, [
      for (final MapEntry(key: weekday, value: ranges) in week.entries)
        for (final range in ranges)
          {'weekday': weekday, 'opens': range.opens, 'closes': range.closes},
    ]),
  );

  Week _read(http.Response response) {
    final week = <int, List<OpenHours>>{};
    for (final range in ApiClient.read(response) as List) {
      week.putIfAbsent(range['weekday'] as int, () => []).add((
        opens: range['opens'] as String,
        closes: range['closes'] as String,
      ));
    }
    return week;
  }
}

/// What is wrong with the ranges of one day, or null if they are fine.
/// The server checks the same rules again.
String? dayError(List<OpenHours> ranges) {
  if (ranges.any((range) => range.closes.compareTo(range.opens) <= 0)) {
    return 'שעת הסגירה צריכה להיות אחרי שעת הפתיחה.';
  }
  final sorted = [...ranges]..sort((a, b) => a.opens.compareTo(b.opens));
  for (var i = 1; i < sorted.length; i++) {
    if (sorted[i].opens.compareTo(sorted[i - 1].closes) < 0) {
      return 'יש חפיפה בין השעות.';
    }
  }
  return null;
}
