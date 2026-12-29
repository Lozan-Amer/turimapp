// AI-assisted (Claude), TUR-35. Needs human review.
import '../api_client.dart';

/// An appointment as the customer sees it. The times are text such as "09:15".
typedef MyAppointment = ({
  DateTime day,
  String starts,
  String ends,
  String business,
  String service,
});

/// Loads the appointments of the signed-in customer.
class AppointmentsApi {
  AppointmentsApi(this._api);

  final ApiClient _api;

  /// The appointments that did not end yet, the nearest first.
  Future<List<MyAppointment>> load() async {
    final appointments =
        ApiClient.read(await _api.send('GET', '/me/appointments')) as List;
    return [
      for (final appointment in appointments)
        (
          day: DateTime.parse(appointment['day'] as String),
          starts: appointment['starts'] as String,
          ends: appointment['ends'] as String,
          business: appointment['business']['name'] as String,
          service: appointment['service']['name'] as String,
        ),
    ];
  }
}
