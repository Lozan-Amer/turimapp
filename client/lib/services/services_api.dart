// AI-assisted (Claude), TUR-15. Needs human review.
import 'package:http/http.dart' as http;

import '../api_client.dart';
import '../auth/auth_service.dart';

/// Something a customer can book, and about how long it takes.
typedef Service = ({String id, String name, int minutes});

List<Service> readServices(http.Response response) => [
  for (final service in ApiClient.read(response) as List)
    (
      id: service['id'] as String,
      name: service['name'] as String,
      minutes: service['duration_minutes'] as int,
    ),
];

/// Loads and changes the services of the signed-in owner.
class ServicesApi {
  ServicesApi(this._api);

  static const _path = '/me/services';

  final ApiClient _api;

  Future<List<Service>> load() async =>
      readServices(await _api.send('GET', _path));

  /// Adds a service, or changes the one with this [id].
  Future<void> save({
    required String? id,
    required String name,
    required int minutes,
  }) async {
    final body = {'name': name, 'duration_minutes': minutes};
    final response = id == null
        ? await _api.send('POST', _path, body)
        : await _api.send('PUT', '$_path/$id', body);
    if (response.statusCode == 409) {
      throw const AppError('כבר יש שירות בשם הזה.');
    }
    if (response.statusCode == 404) {
      throw const AppError('השירות הזה כבר נמחק.');
    }
    ApiClient.read(response);
  }

  Future<void> delete(String id) async {
    final response = await _api.send('DELETE', '$_path/$id');
    // 404 means that it was already deleted, for example in another tab.
    if (response.statusCode != 204 && response.statusCode != 404) {
      ApiClient.read(response);
    }
  }
}

/// A duration in words, for quarters of an hour: 45 דקות, שעה וחצי, 3 שעות.
String durationText(int minutes) {
  final rest = minutes % 60;
  final hours = switch (minutes ~/ 60) {
    0 => null,
    1 => 'שעה',
    2 => 'שעתיים',
    final count => '$count שעות',
  };
  if (hours == null) return '$rest דקות';
  return switch (rest) {
    0 => hours,
    15 => '$hours ורבע',
    30 => '$hours וחצי',
    _ => '$hours ו-$rest דקות',
  };
}
