// AI-assisted (Claude), TUR-13. Needs human review.
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_service.dart';

enum Role { owner, customer }

class Profile {
  const Profile({required this.name, required this.role});

  final String name;
  final Role role;
}

/// Talks to our FastAPI server about the profile of the signed-in user.
class ProfileApi {
  ProfileApi(this._http, this._baseUrl, this._token);

  final http.Client _http;
  final String _baseUrl;
  final Future<String?> Function() _token;

  /// The profile, or null if this account has none yet.
  Future<Profile?> load() async {
    final response = await _send('GET');
    return response.statusCode == 404 ? null : _read(response);
  }

  Future<Profile> create(Profile profile) async {
    final response = await _send('POST', {
      'name': profile.name,
      'role': profile.role.name,
    });
    if (response.statusCode == 409) {
      // An earlier try did reach the server, so the profile is there.
      return _read(await _send('GET'));
    }
    return _read(response);
  }

  Future<http.Response> _send(String method, [Object? body]) async {
    try {
      final request = http.Request(method, Uri.parse('$_baseUrl/me'));
      request.headers['Authorization'] = 'Bearer ${await _token()}';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await _http
          .send(request)
          .timeout(const Duration(seconds: 15));
      return await http.Response.fromStream(response);
    } on Exception {
      throw const AppError('אין חיבור לשרת. אפשר לנסות שוב.');
    }
  }

  Profile _read(http.Response response) {
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw AppError(
        response.statusCode == 401
            ? 'צריך להתחבר מחדש.'
            : 'השרת לא הצליח לטפל בבקשה. אפשר לנסות שוב.',
      );
    }
    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    return Profile(
      name: json['name'] as String,
      role: Role.values.byName(json['role'] as String),
    );
  }
}
