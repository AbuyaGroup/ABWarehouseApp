import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Alamat backend abuya-portal. Set waktu run/build:
///   flutter run --dart-define=API_URL=http://192.168.1.73:8000
/// Default-nya alamat laptop dev di jaringan lokal.
const apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://192.168.1.73:8000',
);

/// Izin yang wajib dipunya akun buat pakai aplikasi HP.
const countPermission = 'wh.count.input';

class ApiException implements Exception {
  ApiException(this.message, {this.status});

  final String message;
  final int? status;

  @override
  String toString() => message;
}

/// Client ke API abuya-portal (FastAPI).
///
/// - Token JWT + username/password disimpan di secure storage.
/// - Portal nutup sesi kalau idle > 30 menit. Kalau request dapet 401,
///   client login ulang otomatis pakai password yang disimpan, lalu ngulang
///   request-nya sekali.
/// - Kalau login ulang gagal (password diganti, akun dipakai di perangkat
///   lain, dll), sesi lokal dihapus dan [user] jadi null -> AuthGate balik
///   ke halaman login dengan pesan di [signOutReason].
class Api {
  Api._();
  static final Api instance = Api._();

  static const _storage = FlutterSecureStorage();
  static const _kToken = 'api_token';
  static const _kUsername = 'api_username';
  static const _kPassword = 'api_password';
  static const _timeout = Duration(seconds: 20);

  final http.Client _client = http.Client();

  /// User yang sedang login (hasil /api/auth/me), null kalau belum login.
  final ValueNotifier<Map<String, dynamic>?> user = ValueNotifier(null);

  /// Alasan terakhir user dikeluarin otomatis (ditampilin di halaman login).
  String? signOutReason;

  String? _token;
  String? _username;
  String? _password;
  Future<void>? _relogin;

  String get username => (user.value?['username'] ?? _username ?? '').toString();

  // ------------------------------------------------------------------ auth

  /// Dipanggil sekali waktu app dibuka: pakai token yang tersimpan kalau masih
  /// berlaku, atau login ulang pakai password yang tersimpan.
  Future<void> restore() async {
    try {
      _token = await _storage.read(key: _kToken);
      _username = await _storage.read(key: _kUsername);
      _password = await _storage.read(key: _kPassword);
    } catch (e) {
      debugPrint('Gagal baca secure storage: $e');
    }
    if (_token == null && _password == null) return;
    try {
      user.value = await get('/api/auth/me');
    } on ApiException catch (e) {
      // Offline: tetap anggap login kalau ada kredensial, biar antrian scan
      // tetap bisa dibuka. Request berikutnya bakal nyoba lagi.
      if (e.status == null && _username != null) {
        user.value = {'username': _username, 'role': '-', 'permissions': []};
      }
    }
  }

  Future<void> login(String username, String password) async {
    final data = await _send(
      'POST',
      '/api/auth/login',
      body: {
        'username': username.trim().toLowerCase(),
        'password': password,
        'remember': true,
      },
      auth: false,
    );
    final u = Map<String, dynamic>.from(data['user'] as Map);
    final perms = List<String>.from(u['permissions'] ?? const []);
    _token = data['access_token'] as String;
    if (!perms.contains(countPermission)) {
      // Langsung tutup lagi sesinya biar akun gak "nyangkut" di HP ini.
      await _send('POST', '/api/auth/logout', retry: false).catchError((_) {});
      _token = null;
      throw ApiException(
        'Akun ini tidak punya akses Input Hitung Stock Opname. '
        'Pakai akun Checker DC.',
      );
    }
    _username = u['username'] as String;
    _password = password;
    await _storage.write(key: _kToken, value: _token);
    await _storage.write(key: _kUsername, value: _username);
    await _storage.write(key: _kPassword, value: _password);
    signOutReason = null;
    user.value = u;
  }

  Future<void> logout() async {
    try {
      await _send('POST', '/api/auth/logout', retry: false);
    } catch (e) {
      debugPrint('Logout server gagal (diabaikan): $e');
    }
    await _clear();
  }

  Future<void> _clear({String? reason}) async {
    _token = null;
    _password = null;
    signOutReason = reason;
    try {
      await _storage.delete(key: _kToken);
      await _storage.delete(key: _kPassword);
    } catch (_) {}
    user.value = null;
  }

  Future<void> _reloginOnce() {
    return _relogin ??= () async {
      try {
        final u = _username, p = _password;
        if (u == null || p == null) {
          throw ApiException('Sesi berakhir. Silakan login lagi.', status: 401);
        }
        await login(u, p);
      } finally {
        _relogin = null;
      }
    }();
  }

  // --------------------------------------------------------------- requests

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send('GET', path, query: query);

  Future<dynamic> post(String path, Object? body) =>
      _send('POST', path, body: body);

  Future<dynamic> put(String path, Object? body) =>
      _send('PUT', path, body: body);

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? body,
    bool auth = true,
    bool retry = true,
  }) async {
    final uri = Uri.parse('$apiUrl$path').replace(
      queryParameters: query?.map((k, v) => MapEntry(k, v.toString())),
    );
    final req = http.Request(method, uri)
      ..headers['Accept'] = 'application/json'
      ..headers['User-Agent'] = 'ScanKuy Android';
    if (auth && _token != null) req.headers['Authorization'] = 'Bearer $_token';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }

    http.Response res;
    try {
      res = await http.Response.fromStream(
        await _client.send(req).timeout(_timeout),
      ).timeout(_timeout);
    } on TimeoutException {
      throw ApiException('Server tidak merespons. Cek koneksi lalu coba lagi.');
    } on SocketException {
      throw ApiException('Gagal terhubung ke server ($apiUrl). Cek koneksi.');
    } on http.ClientException catch (e) {
      throw ApiException('Gagal terhubung ke server: ${e.message}');
    }

    if (res.statusCode == 401 && auth && retry) {
      try {
        await _reloginOnce();
      } on ApiException catch (e) {
        // Masih offline -> jangan buang sesi, cukup lempar errornya.
        if (e.status == null) rethrow;
        await _clear(reason: e.message);
        rethrow;
      }
      return _send(method, path, query: query, body: body, retry: false);
    }

    final text = utf8.decode(res.bodyBytes);
    final data = text.isEmpty ? null : _tryJson(text);
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    throw ApiException(_detail(data, res.statusCode), status: res.statusCode);
  }

  static dynamic _tryJson(String text) {
    try {
      return jsonDecode(text);
    } catch (_) {
      return text;
    }
  }

  /// FastAPI ngirim {"detail": "..."} atau {"detail": [{"msg": ...}]}.
  static String _detail(dynamic data, int status) {
    final d = data is Map ? data['detail'] : null;
    if (d is String && d.isNotEmpty) return d;
    if (d is List && d.isNotEmpty) {
      return d
          .map((e) => e is Map ? (e['msg'] ?? e).toString() : e.toString())
          .join('; ');
    }
    return 'Request gagal (HTTP $status).';
  }
}

// ------------------------------------------------------------ data mapping
// Ubah bentuk data portal ke bentuk yang dipakai UI app (warisan versi
// Supabase), biar halaman-halaman gak perlu banyak berubah.

/// DC portal {id, code, name} -> {id, nama, sub}.
Map<String, dynamic> mapDc(Map dc) => {
  'id': dc['id'].toString(),
  'nama': (dc['name'] ?? '').toString(),
  'sub': (dc['code'] ?? '').toString(),
};

/// Sesi portal {id, name, session_date, created_at, dc} ->
/// {id, nama, tanggal, created_at, dc_id, _dcNama}.
Map<String, dynamic> mapSession(Map s) {
  final dc = s['dc'] is Map ? s['dc'] as Map : const {};
  return {
    'id': s['id'].toString(),
    'nama': (s['name'] ?? '').toString(),
    'tanggal': s['session_date'],
    'created_at': s['created_at'],
    'status': s['status'],
    'dc_id': dc['id']?.toString(),
    '_dcNama': (dc['name'] ?? '').toString(),
  };
}

/// Sesi opname aktif yang bisa diakses user (opsional difilter per DC).
Future<List<Map<String, dynamic>>> fetchActiveSessions({String? dcId}) async {
  final data = await Api.instance.get(
    '/api/wh/sessions',
    query: {'status': 'Aktif', 'size': 100, 'branch_id': ?dcId},
  );
  return [for (final s in (data['items'] as List)) mapSession(s as Map)];
}
