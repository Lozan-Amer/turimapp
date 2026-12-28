// AI-assisted (Claude), TUR-13 and TUR-14. Needs human review.
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth/auth_service.dart';

/// Sends requests to our FastAPI server, with the proof of who is signed in.
class ApiClient {
  ApiClient(this._http, this._baseUrl, this._token);

  final http.Client _http;
  final String _baseUrl;
  final Future<String?> Function() _token;

  Future<http.Response> send(String method, String path, [Object? body]) async {
    try {
      final request = http.Request(method, Uri.parse('$_baseUrl$path'));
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

  /// The JSON of a successful answer. Any other answer becomes an [AppError].
  static Object? read(http.Response response) {
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw AppError(
        response.statusCode == 401
            ? 'צריך להתחבר מחדש.'
            : 'השרת לא הצליח לטפל בבקשה. אפשר לנסות שוב.',
      );
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }
}
