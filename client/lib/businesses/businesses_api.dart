// AI-assisted (Claude), TUR-34 and TUR-16. Needs human review.
import 'package:http/http.dart' as http;

import '../api_client.dart';
import '../auth/auth_service.dart';
import '../services/services_api.dart';

/// A business that a customer can choose.
typedef Business = ({String id, String name});

/// The times of one day when a service can start, such as "09:15".
typedef FreeDay = ({DateTime day, List<String> times});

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

  /// The owner may delete a service while a customer looks at it.
  http.Response _found(http.Response response) => response.statusCode == 404
      ? throw const AppError('השירות הזה כבר לא קיים. אפשר לחזור ולבחור אחר.')
      : response;
}
