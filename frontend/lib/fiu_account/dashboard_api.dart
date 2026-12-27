import 'dart:async';
import 'dart:convert';

import '../fiu_pilot/api.dart' show PilotApi;

class DashboardFailure implements Exception {
  const DashboardFailure(this.message, {this.expired = false});
  final String message;
  final bool expired;
}

typedef AccountInfo = ({int id, String name, bool admin, bool enabled});
typedef Directory = ({List<AccountInfo> items, int? next});
typedef Summary = ({String area, DateTime generated, Map<String, int> counts});

class DashboardApi {
  const DashboardApi(this.pilot, this._token);
  final PilotApi pilot;
  final String _token;

  static const _expired = DashboardFailure(
    'Administrator access required. Sign in again.',
    expired: true,
  );
  static const _invalid = DashboardFailure(
    'Dashboard data is incomplete. Refresh to try again.',
  );

  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, String> query,
  ) async {
    if (_token.trim().isEmpty) {
      throw _expired;
    }
    final root = pilot.base.replaceFirst(RegExp(r'/+$'), '');
    final base = Uri.parse('$root/admin/dashboard$path');
    if (base.host.isEmpty ||
        (base.scheme != 'https' &&
            !(base.scheme == 'http' &&
                const {'127.0.0.1', 'localhost', '::1'}.contains(base.host)))) {
      throw const DashboardFailure('Use a secure server for the dashboard.');
    }
    try {
      final response = await pilot.client
          .get(
            base.replace(queryParameters: query),
            headers: {
              'Authorization': 'Bearer $_token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw _expired;
      }
      if (response.statusCode == 404) {
        throw const DashboardFailure(
          'Dashboard unavailable. Check the API version and campus area.',
        );
      }
      if (response.statusCode != 200) {
        throw const DashboardFailure(
          'Dashboard unavailable. Try again shortly.',
        );
      }
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is! Map<String, dynamic>) {
        throw _invalid;
      }
      return json;
    } on DashboardFailure {
      rethrow;
    } on FormatException {
      throw _invalid;
    } on TimeoutException {
      throw const DashboardFailure('The request timed out. Tap retry.');
    } catch (_) {
      throw const DashboardFailure(
        'Connection failed. Check your network and retry.',
      );
    }
  }

  Future<Summary> summary() async {
    final data = await _get('', {'area_id': '${pilot.area}'});
    final area = data['area_name'], when = data['generated_at'];
    final at = when is String ? DateTime.tryParse(when) : null;
    if (data['area_id'] != pilot.area ||
        area is! String ||
        area.trim().isEmpty ||
        at == null) {
      throw _invalid;
    }
    final c = <String, int>{};
    for (final k in [
      'accounts',
      'enabled',
      'admins',
      'new_accounts',
      'reports',
      'new_reports',
      'pending',
      'approved',
      'resolved',
      'rejected',
      'expired_approved',
    ]) {
      final n = data[k];
      if (n is! int || n < 0) {
        throw _invalid;
      }
      c[k] = n;
    }
    if (c['enabled']! > c['accounts']! ||
        c['admins']! > c['accounts']! ||
        c['new_accounts']! > c['accounts']! ||
        c['new_reports']! > c['reports']! ||
        c['expired_approved']! > c['approved']! ||
        c['pending']! + c['approved']! + c['resolved']! + c['rejected']! !=
            c['reports']) {
      throw _invalid;
    }
    return (
      area: area.trim(),
      generated: at.toLocal(),
      counts: Map<String, int>.unmodifiable(c),
    );
  }

  Future<Directory> directory(String filter, {int? before}) async {
    final data = await _get('/accounts', {
      'state': filter,
      'limit': '10',
      if (before != null) 'before': '$before',
    });
    final rows = data['items'], next = data['next_before'];
    if (rows is! List || rows.length > 10 || !data.containsKey('next_before')) {
      throw _invalid;
    }
    final accounts = <AccountInfo>[];
    int? last = before;
    for (final row in rows) {
      if (row is! Map) {
        throw _invalid;
      }
      final id = row['id'],
          name = row['full_name'],
          role = row['role'],
          enabled = row['is_active'];
      if (id is! int ||
          id < 1 ||
          (last != null && id >= last) ||
          name is! String ||
          (role != 'user' && role != 'admin') ||
          enabled is! bool ||
          (filter == 'enabled' && !enabled) ||
          (filter == 'disabled' && enabled) ||
          (filter == 'admin' && role != 'admin')) {
        throw _invalid;
      }
      last = id;
      accounts.add((
        id: id,
        name: name.trim().isEmpty ? 'Account #$id' : name.trim(),
        admin: role == 'admin',
        enabled: enabled,
      ));
    }
    if (next != null && (next is! int || accounts.isEmpty || next != last)) {
      throw _invalid;
    }
    return (items: accounts, next: next as int?);
  }
}
