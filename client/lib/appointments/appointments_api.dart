// AI-assisted (Claude), TUR-35 and TUR-21. Needs human review.
import '../api_client.dart';
import '../auth/auth_service.dart';

/// An appointment as the customer sees it. The times are text such as "09:15".
typedef MyAppointment = ({
  String id,
  DateTime day,
  String starts,
  String ends,
  String business,
  String service,

  /// Whether it is still possible to cancel. The server decides, by its own clock.
  bool canChange,
});

/// Loads and cancels the appointments of the signed-in customer.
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
          id: appointment['id'] as String,
          day: DateTime.parse(appointment['day'] as String),
          starts: appointment['starts'] as String,
          ends: appointment['ends'] as String,
          business: appointment['business']['name'] as String,
          service: appointment['service']['name'] as String,
          canChange: appointment['can_change'] as bool,
        ),
    ];
  }

  Future<void> cancel(String id) async {
    final response = await _api.send('DELETE', '/me/appointments/$id');
    if (response.statusCode == 409) {
      throw const AppError(
        'כבר אי אפשר לבטל את התור באפליקציה. צריך לפנות לעסק.',
      );
    }
    // 404 means that it was already cancelled, for example in another tab.
    if (response.statusCode != 204 && response.statusCode != 404) {
      ApiClient.read(response);
    }
  }
}
