// AI-assisted (Claude), TUR-13. Needs human review.
import 'package:http/http.dart' as http;

import '../api_client.dart';

enum Role { owner, customer }

class Profile {
  const Profile({required this.name, required this.role, this.businessName});

  final String name;
  final Role role;

  /// Null for a customer, and for an owner who did not give it yet.
  final String? businessName;
}

/// Talks to our FastAPI server about the profile of the signed-in user.
class ProfileApi {
  ProfileApi(this._api);

  final ApiClient _api;

  /// The profile, or null if this account has none yet.
  Future<Profile?> load() async {
    final response = await _api.send('GET', '/me');
    return response.statusCode == 404 ? null : _read(response);
  }

  Future<Profile> create(Profile profile) async {
    final response = await _api.send('POST', '/me', {
      'name': profile.name,
      'role': profile.role.name,
      'business_name': ?profile.businessName,
    });
    if (response.statusCode == 409) {
      // An earlier try did reach the server, so the profile is there.
      return _read(await _api.send('GET', '/me'));
    }
    return _read(response);
  }

  /// Saves the name of the owner's business, and returns the new profile.
  Future<Profile> nameBusiness(String name) async {
    ApiClient.read(await _api.send('PUT', '/me/business', {'name': name}));
    return _read(await _api.send('GET', '/me'));
  }

  Profile _read(http.Response response) {
    final json = ApiClient.read(response) as Map;
    return Profile(
      name: json['name'] as String,
      role: Role.values.byName(json['role'] as String),
      businessName: json['business_name'] as String?,
    );
  }
}
