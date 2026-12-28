// AI-assisted (Claude), TUR-34. Needs human review.
import '../api_client.dart';

/// A business that a customer can choose.
typedef Business = ({String id, String name});

/// Loads the businesses for the signed-in customer.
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
}
