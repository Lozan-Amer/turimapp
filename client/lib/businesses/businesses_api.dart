// AI-assisted (Claude), TUR-34, TUR-16, TUR-17 and TUR-18. Needs human review.
import 'package:http/http.dart' as http;

import '../api_client.dart';
import '../auth/auth_service.dart';
import '../services/services_api.dart';

/// A business that a customer can choose.
typedef Business = ({String id, String name});

/// The times of one day when a service can start, such as "09:15".
typedef FreeDay = ({DateTime day, List<String> times});

/// The chosen time is no longer free, usually because someone else booked it.
class TimeTakenError extends AppError {
  const TimeTakenError() : super('השעה הזו כבר לא פנויה.');
}

/// Loads the businesses, and what can be booked in them, for the signed-in customer.
class BusinessesApi {
  BusinessesApi(this._api);

  final ApiClient _api;

  Future<List<Business>> load() async {
    final businesses =
        ApiClient.read(await _api.send('GET', '/businesses')) as List;
    return [
      for (final business in businesses)
        (id: business['id'] as String, name: business['name'] as String),
    ];
  }

  Future<List<Service>> loadServices(Business business) async => readServices(
    _found(await _api.send('GET', '/businesses/${business.id}/services')),
  );

  /// The coming days in order, also the ones without free times.
  Future<List<FreeDay>> loadFreeTimes(
    Business business,
    Service service,
  ) async {
    final path = '/businesses/${business.id}/services/${service.id}/free-times';
    final days = ApiClient.read(_found(await _api.send('GET', path))) as List;
    return [
      for (final day in days)
        (
          day: DateTime.parse(day['day'] as String),
          times: (day['times'] as List).cast<String>(),
        ),
    ];
  }

  /// Books [time] on [day]. Throws [TimeTakenError] when it is not free anymore.
  Future<void> book(
    Business business,
    Service service,
    DateTime day,
    String time,
  ) async {
    final path =
        '/businesses/${business.id}/services/${service.id}/appointments';
    final body = {
      'day': day.toIso8601String().substring(0, 10),
      'starts': time,
    };
    final response = _found(await _api.send('POST', path, body));
    if (response.statusCode == 409) throw const TimeTakenError();
    ApiClient.read(response);
  }

  /// The owner may delete a service while a customer looks at it.
  http.Response _found(http.Response response) => response.statusCode == 404
      ? throw const AppError('השירות הזה כבר לא קיים. אפשר לחזור ולבחור אחר.')
      : response;
}
