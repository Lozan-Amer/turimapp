// AI-assisted (Claude), TUR-35, TUR-21 and TUR-20. Needs human review.
import 'package:http/http.dart' as http;

import '../api_client.dart';
import '../auth/auth_service.dart';
import '../businesses/businesses_api.dart';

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

  /// Whether it can also move. Not when the owner deleted the service.
  bool canMove,
});

/// Loads, moves and cancels the appointments of the signed-in customer.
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
          canMove: appointment['can_move'] as bool,
        ),
    ];
  }

  /// The times that this appointment can move to.
  Future<List<FreeDay>> loadFreeTimes(String id) async => readFreeDays(
    _movable(await _api.send('GET', '/me/appointments/$id/free-times')),
  );

  /// Moves the appointment to [time] on [day]. Throws [TimeTakenError] when it
  /// is not free anymore. After any error it is safe to try again.
  Future<void> move(String id, DateTime day, String time) async {
    final response = _movable(
      await _api.send('PUT', '/me/appointments/$id', chosenTime(day, time)),
    );
    if (response.statusCode == 409) throw const TimeTakenError();
    ApiClient.read(response);
  }

  /// The deadline may pass, the owner may delete the service, and another tab
  /// may cancel, all while the customer chooses a time.
  http.Response _movable(http.Response response) =>
      switch (response.statusCode) {
        403 => throw const AppError(
          'כבר אי אפשר לשנות את המועד באפליקציה. צריך לפנות לעסק.',
        ),
        404 => throw const AppError('התור הזה כבר לא קיים.'),
        _ => response,
      };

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
