import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../fiu_pilot/api.dart' show profiles;

class AuthFailure implements Exception {
  final String message;
  final bool expired;
  const AuthFailure(this.message, {this.expired = false});
  @override
  String toString() => message;
}

// A token only lives in this app instance. Never print it or write it to disk.
class Session {
  final String token, email, name, role;
  final String? profile;
  const Session(this.token, this.email, this.name, this.role, this.profile);
}

class AuthApi {
  final http.Client client;
  final String base;
  AuthApi(
    this.client, {
    this.base = const String.fromEnvironment(
      'API_URL',
      defaultValue: 'http://127.0.0.1:8000',
    ),
  });

  Uri _uri(String path) =>
      Uri.parse(base.replaceFirst(RegExp(r'/+$'), '') + path);

  Future<http.Response> _send(Future<http.Response> request) async {
    try {
      final result = await request.timeout(const Duration(seconds: 18));
      if (result.statusCode == 429) {
        throw const AuthFailure('Too many attempts. Try again later.');
      }
      if (result.statusCode >= 500) {
        throw const AuthFailure('Server unavailable. Try again later.');
      }
      return result;
    } on TimeoutException {
      throw const AuthFailure(
        'Request timed out. If you just registered, try signing in first.',
      );
    } on http.ClientException {
      throw const AuthFailure(
        'Cannot reach the server. Check your connection and API address.',
      );
    }
  }

  Map<String, dynamic> _read(http.Response response) {
    try {
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      if (value is Map<String, dynamic>) {
        return value;
      }
    } on FormatException {
      throw const AuthFailure('Invalid server response.');
    }
    throw const AuthFailure('Could not read the account details.');
  }

  Future<void> register(
    String name,
    String email,
    String password,
    String profile,
  ) async {
    if (!profiles.containsKey(profile)) {
      throw const AuthFailure('Choose a mobility profile.');
    }
    final r = await _send(
      client.post(
        _uri('/auth/register'),
        headers: {'Content-Type': 'application/json; charset=utf-8'},
        body: jsonEncode({
          'full_name': name.trim(),
          'email': email.trim(),
          'password': password,
          'mobility_profile': profile,
        }),
      ),
    );
    if (r.statusCode == 200 || r.statusCode == 201) {
      return;
    }
    if (r.statusCode == 409) {
      throw const AuthFailure(
        'This email may already be registered. Try signing in.',
      );
    }
    if (r.statusCode == 422) {
      final details = _read(r)['detail'];
      final fields = <String>{};
      const titles = {
        'full_name': 'full name',
        'email': 'email',
        'password': 'password',
        'mobility_profile': 'mobility profile',
      };
      if (details is List) {
        for (final item in details) {
          if (item is! Map) {
            continue;
          }
          final loc = item['loc'];
          if (loc is List && loc.isNotEmpty && titles.containsKey(loc.last)) {
            fields.add(titles[loc.last]!);
          }
        }
      }
      if (fields.isNotEmpty) {
        throw AuthFailure('Check these fields — ${fields.join(', ')}.');
      }
    }
    throw AuthFailure(
      'Could not register (HTTP ${r.statusCode}). Check your details or sign in.',
    );
  }

  Future<Session> login(String email, String password) async {
    final address = email.trim();
    final uri = _uri('/auth/login');
    var r = await _send(
      client.post(uri, body: {'username': address, 'password': password}),
    );
    // Some backend versions accept JSON. Never retry wrong credentials.
    if (r.statusCode == 422) {
      r = await _send(
        client.post(
          uri,
          headers: {'Content-Type': 'application/json; charset=utf-8'},
          body: jsonEncode({'email': address, 'password': password}),
        ),
      );
    }
    if ([400, 401, 403].contains(r.statusCode)) {
      throw const AuthFailure(
        'Could not sign in. Check your email and password.',
      );
    }
    if (r.statusCode != 200) {
      throw AuthFailure('Sign-in failed (HTTP ${r.statusCode}).');
    }
    final token = _read(r)['access_token'];
    if (token is! String || token.trim().isEmpty) {
      throw const AuthFailure('No session token received.');
    }
    return me(token);
  }

  Future<Session> updateProfile(
    Session current,
    String name,
    String? profile,
  ) async {
    final clean = name.trim();
    if (current.token.trim().isEmpty) {
      throw const AuthFailure('Please sign in again.', expired: true);
    }
    if (clean.isEmpty) {
      throw const AuthFailure('Enter your full name.');
    }
    if (profile != current.profile && !profiles.containsKey(profile)) {
      throw const AuthFailure('Choose a mobility profile.');
    }
    final changes = <String, dynamic>{
      if (clean != current.name) 'full_name': clean,
      if (profile != current.profile) 'mobility_profile': profile,
    };
    if (changes.isEmpty) {
      return current;
    }

    final http.Response response;
    try {
      response = await client
          .patch(
            _uri('/auth/me'),
            headers: {
              'Authorization': 'Bearer ${current.token}',
              'Content-Type': 'application/json; charset=utf-8',
            },
            body: jsonEncode(changes),
          )
          .timeout(const Duration(seconds: 18));
    } on TimeoutException {
      throw const AuthFailure(
        'Save timed out. Cancel and refresh your profile to check the result.',
      );
    } on http.ClientException {
      throw const AuthFailure(
        'Connection lost. Cancel and refresh your profile to check the result.',
      );
    }
    if (response.statusCode == 401) {
      throw const AuthFailure(
        'Session expired. Please sign in again.',
        expired: true,
      );
    }
    if (response.statusCode == 403) {
      throw const AuthFailure('Your account cannot edit this profile.');
    }
    if (response.statusCode == 429) {
      throw const AuthFailure('Too many requests. Please try again later.');
    }
    if ([400, 422].contains(response.statusCode)) {
      throw AuthFailure(
        'Check the name and mobility profile (HTTP ${response.statusCode}).',
      );
    }
    if (![200, 204].contains(response.statusCode)) {
      throw AuthFailure(
        'Could not confirm changes (HTTP ${response.statusCode}). Cancel and refresh your profile.',
      );
    }

    // Read back the saved account, including server-owned fields and permissions.
    final Session fresh;
    try {
      fresh = await me(current.token);
    } on AuthFailure catch (e) {
      if (e.expired) {
        rethrow;
      }
      throw const AuthFailure(
        'Save could not be verified. Cancel and refresh your profile.',
      );
    }
    if (fresh.email != current.email ||
        (changes.containsKey('full_name') && clean != fresh.name) ||
        (changes.containsKey('mobility_profile') && profile != fresh.profile)) {
      throw const AuthFailure(
        'Saved values did not match. Cancel and refresh your profile.',
      );
    }
    return fresh;
  }

  Future<Session> me(String token) async {
    final r = await _send(
      client.get(_uri('/auth/me'), headers: {'Authorization': 'Bearer $token'}),
    );
    if (r.statusCode == 401 || r.statusCode == 403) {
      throw const AuthFailure(
        'Session expired. Please sign in again.',
        expired: true,
      );
    }
    if (r.statusCode != 200) {
      throw AuthFailure('Could not load your profile (HTTP ${r.statusCode}).');
    }
    final body = _read(r);
    final email = body['email'], name = body['full_name'];
    final profile = body['mobility_profile'];
    if (email is! String || email.trim().isEmpty) {
      throw const AuthFailure('Missing email in profile.');
    }
    return Session(
      token,
      email,
      name is String && name.trim().isNotEmpty ? name.trim() : 'FIU user',
      body['role'] == 'admin' ? 'Administrator' : 'User',
      profile is String && profiles.containsKey(profile) ? profile : null,
    );
  }
}
