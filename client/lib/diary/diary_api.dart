// AI-assisted (Claude), TUR-19 and TUR-36. Needs human review.
import '../api_client.dart';

/// An appointment as the owner sees it. The times are text such as "09:15".
typedef DiaryAppointment = ({
  String starts,
  String ends,
  String service,
  String customer,
});

/// The appointments of one day, by time.
typedef Diary = ({DateTime day, List<DiaryAppointment> appointments});

/// Loads the diary of the signed-in owner.
class DiaryApi {
  DiaryApi(this._api);

  final ApiClient _api;

  /// Today and the days after it, as far ahead as a customer can book. The
  /// server decides which day is today, by the clock in Israel.
  Future<List<Diary>> loadDays() async {
    final days =
        ApiClient.read(await _api.send('GET', '/me/appointments/days')) as List;
    return [
      for (final diary in days)
        (
          day: DateTime.parse(diary['day'] as String),
          appointments: [
            for (final appointment in diary['appointments'] as List)
              (
                starts: appointment['starts'] as String,
                ends: appointment['ends'] as String,
                service: appointment['service_name'] as String,
                customer: appointment['customer_name'] as String,
              ),
          ],
        ),
    ];
  }
}
